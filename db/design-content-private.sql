-- Candidate: content, calendar and registrations. Isolated CI only.
begin;
create table ibo_next.content_items(
 id bigint generated always as identity primary key,
 kind text not null check(kind in ('event','announcement','devotional')),
 audience text not null check(audience in ('church','legend')),
 group_id bigint references ibo_next.legend_groups(id),
 title text not null check(length(btrim(title)) between 1 and 160),
 body text not null default '' check(length(body)<=12000),
 starts_at timestamptz, ends_at timestamptz, location text check(length(location)<=300),
 registration_open boolean not null default false,
 capacity integer check(capacity>0),
 state text not null default 'draft' check(state in ('draft','published','archived')),
 created_by uuid not null references ibo_next.accounts(user_id),
 created_at timestamptz not null default now(),
 published_at timestamptz,
 check((audience='church' and group_id is null) or (audience='legend' and group_id is not null)),
 check((kind='event' and starts_at is not null and (ends_at is null or ends_at>=starts_at)) or (kind<>'event' and starts_at is null and ends_at is null and not registration_open and capacity is null))
);
create table ibo_next.event_registrations(
 event_id bigint references ibo_next.content_items(id) on delete restrict,
 user_id uuid references ibo_next.accounts(user_id) on delete restrict,
 registered_at timestamptz not null default now(),
 cancelled_at timestamptz,
 primary key(event_id,user_id)
);
alter table ibo_next.content_items enable row level security;
alter table ibo_next.event_registrations enable row level security;
revoke all on ibo_next.content_items,ibo_next.event_registrations from public,anon,authenticated;
revoke all on all sequences in schema ibo_next from public,anon,authenticated;
create function ibo_next.content_visible(p_audience text,p_group bigint) returns boolean
language sql stable security definer set search_path='' as $$
 select ibo_next.actor_tier() is not null and (
 (p_audience='church' and exists(select 1 from ibo_next.my_member()))
 or (p_audience='legend' and (exists(select 1 from ibo_next.legend_members l where l.user_id=auth.uid() and l.active and l.group_id=p_group)
 or exists(select 1 from ibo_next.legend_managers g where g.user_id=auth.uid() and g.group_id=p_group))))
$$;
create function ibo_next.content_manage(p_audience text,p_group bigint) returns boolean
language sql stable security definer set search_path='' as $$
 select coalesce(ibo_next.actor_tier() in ('admin','general'),false) or
 (ibo_next.actor_tier() is not null and ((p_audience='church' and ibo_next.can_use('church.content.manage')) or
 (p_audience='legend' and exists(select 1 from ibo_next.legend_managers g where g.user_id=auth.uid() and g.group_id=p_group))))
$$;
create function ibo_next.list_content(p_audience text,p_kind text) returns table(id bigint,kind text,title text,body text,starts_at timestamptz,ends_at timestamptz,location text,registration_open boolean,registered boolean)
language sql stable security definer set search_path='' as $$
 select c.id,c.kind,c.title,c.body,c.starts_at,c.ends_at,c.location,
 c.registration_open and c.starts_at>now(),exists(select 1 from ibo_next.event_registrations r where r.event_id=c.id and r.user_id=auth.uid() and r.cancelled_at is null)
 from ibo_next.content_items c where c.state='published' and c.audience=p_audience and c.kind=p_kind and ibo_next.content_visible(c.audience,c.group_id)
 order by case when c.kind='event' then c.starts_at end asc,c.published_at desc,c.id desc limit 100
$$;
create function ibo_next.create_content(p_kind text,p_audience text,p_group bigint,p_title text,p_body text,p_start timestamptz,p_end timestamptz,p_location text,p_registration boolean,p_capacity integer) returns bigint
language plpgsql security definer set search_path='' as $$
declare v_id bigint;
begin
 if not coalesce(ibo_next.content_manage(p_audience,p_group),false) then raise exception 'Acesso negado'; end if;
 insert into ibo_next.content_items(kind,audience,group_id,title,body,starts_at,ends_at,location,registration_open,capacity,created_by)
 values(p_kind,p_audience,p_group,btrim(p_title),coalesce(p_body,''),p_start,p_end,p_location,coalesce(p_registration,false),p_capacity,auth.uid()) returning id into v_id;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'content.create',v_id::text);
 return v_id;
end $$;
create function ibo_next.publish_content(p_id bigint) returns void
language plpgsql security definer set search_path='' as $$
declare c ibo_next.content_items%rowtype;
begin
 select * into c from ibo_next.content_items where id=p_id for update;
 if not found or not coalesce(ibo_next.content_manage(c.audience,c.group_id),false) or c.state<>'draft' then raise exception 'Acesso negado ou conteúdo inválido'; end if;
 update ibo_next.content_items set state='published',published_at=now() where id=p_id;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'content.publish',p_id::text);
 -- Notification fanout intentionally deferred until opt-in and audience policy validated.
end $$;
create function ibo_next.register_event(p_id bigint,p_cancel boolean default false) returns boolean
language plpgsql security definer set search_path='' as $$
declare c ibo_next.content_items%rowtype; v_user uuid:=auth.uid();
begin
 if ibo_next.actor_tier() is null or p_cancel is null then raise exception 'Acesso negado'; end if;
 select * into c from ibo_next.content_items where id=p_id for update;
 if not found or c.kind<>'event' or c.state<>'published' or not coalesce(ibo_next.content_visible(c.audience,c.group_id),false) then raise exception 'Evento indisponível'; end if;
 if p_cancel then
 update ibo_next.event_registrations set cancelled_at=now() where event_id=p_id and user_id=v_user and cancelled_at is null;
 return found;
 end if;
 if exists(select 1 from ibo_next.event_registrations where event_id=p_id and user_id=v_user and cancelled_at is null) then return true; end if;
 if not c.registration_open or c.starts_at<=now() then raise exception 'Inscrições encerradas'; end if;
 if c.capacity is not null and (select count(*) from ibo_next.event_registrations where event_id=p_id and cancelled_at is null)>=c.capacity then raise exception 'Evento lotado'; end if;
 insert into ibo_next.event_registrations(event_id,user_id) values(p_id,v_user)
 on conflict(event_id,user_id) do update set cancelled_at=null,registered_at=now();
 return true;
end $$;
revoke all on all functions in schema ibo_next from public,anon,authenticated;
commit;
