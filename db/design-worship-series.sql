begin;
create table ibo_next.worship_series(
 id bigint generated always as identity primary key,
 title text not null check(length(btrim(title)) between 1 and 160),
 body text not null default '' check(length(body)<=12000),
 location text check(length(location)<=300),
 first_day date not null, last_day date,
 recurrence text not null check(recurrence in ('once','weekly','monthly')),
 weekdays integer[] not null default '{}',
 start_time time not null, end_time time,
 active boolean not null default true,
 created_by uuid not null references ibo_next.accounts(user_id),
 created_at timestamptz not null default now(),
 check(last_day is null or last_day>=first_day),
 check(end_time is null or end_time>start_time),
 check(recurrence<>'weekly' or (cardinality(weekdays)>0 and weekdays <@ array[0,1,2,3,4,5,6] and array_position(weekdays,null) is null))
);
alter table ibo_next.worship_series enable row level security;
revoke all on ibo_next.worship_series from public,anon,authenticated;
alter table ibo_next.content_items add column worship_series_id bigint references ibo_next.worship_series(id);
alter table ibo_next.content_items add column worship_day date;
create unique index worship_one_occurrence on ibo_next.content_items(worship_series_id,worship_day) where worship_series_id is not null;
create function ibo_next.expand_worship(p_id bigint) returns integer language plpgsql security definer set search_path='' as $fn$
declare s ibo_next.worship_series%rowtype; n integer; today date:=(now() at time zone 'America/Sao_Paulo')::date;
begin
 select * into s from ibo_next.worship_series where id=p_id and active for update;
 if not found then return 0;end if;
 insert into ibo_next.content_items(kind,audience,title,body,starts_at,ends_at,location,state,created_by,published_at,worship_series_id,worship_day)
 select 'event','church',s.title,s.body,(d::date+s.start_time) at time zone 'America/Sao_Paulo',case when s.end_time is not null then (d::date+s.end_time) at time zone 'America/Sao_Paulo' end,s.location,'published',s.created_by,now(),s.id,d::date
 from generate_series(greatest(s.first_day,today)::timestamp,least(coalesce(s.last_day,today+90),today+90)::timestamp,interval '1 day') d
 where ((s.recurrence='once' and d::date=s.first_day) or (s.recurrence='weekly' and extract(dow from d)::int=any(s.weekdays)) or (s.recurrence='monthly' and extract(day from d)=extract(day from s.first_day)))
 and (d::date+s.start_time) at time zone 'America/Sao_Paulo'>now()
 on conflict(worship_series_id,worship_day) where worship_series_id is not null do nothing;
 get diagnostics n=row_count;return n;
end $fn$;
create function ibo_next.worship_create(p_title text,p_body text,p_location text,p_first date,p_last date,p_recurrence text,p_weekdays integer[],p_start time,p_end time) returns bigint language plpgsql security definer set search_path='' as $fn$
declare v bigint;
begin
 if coalesce(ibo_next.actor_tier(),'') not in ('admin','general') then raise exception 'Acesso negado';end if;
 if p_first is null or p_first<(now() at time zone 'America/Sao_Paulo')::date or p_first>(now() at time zone 'America/Sao_Paulo')::date+90 then raise exception 'Data inicial inválida';end if;
 insert into ibo_next.worship_series(title,body,location,first_day,last_day,recurrence,weekdays,start_time,end_time,created_by) values(btrim(p_title),coalesce(p_body,''),p_location,p_first,p_last,p_recurrence,coalesce(p_weekdays,'{}'),p_start,p_end,auth.uid()) returning id into v;
 perform ibo_next.expand_worship(v);
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'worship.create',v::text);return v;
end $fn$;
create function ibo_next.worship_list() returns setof ibo_next.worship_series language plpgsql stable security definer set search_path='' as $fn$
begin if coalesce(ibo_next.actor_tier(),'') not in ('admin','general') then raise exception 'Acesso negado';end if;return query select * from ibo_next.worship_series order by active desc,id desc;end $fn$;
create function ibo_next.worship_cancel(p_id bigint) returns boolean language plpgsql security definer set search_path='' as $fn$
begin
 if coalesce(ibo_next.actor_tier(),'') not in ('admin','general') then raise exception 'Acesso negado';end if;
 update ibo_next.worship_series set active=false where id=p_id and active;if not found then return false;end if;
 update ibo_next.content_items set state='archived',registration_open=false,revision=revision+1 where worship_series_id=p_id and starts_at>now() and state<>'archived';
 update ibo_next.event_registrations r set cancelled_at=now() where cancelled_at is null and exists(select 1 from ibo_next.content_items c where c.id=r.event_id and c.worship_series_id=p_id and c.starts_at>now());
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'worship.cancel',p_id::text);return true;
end $fn$;
create function ibo_next.worship_refresh() returns integer language plpgsql security definer set search_path='' as $fn$
declare v bigint;n integer:=0;
begin
 for v in select id from ibo_next.worship_series where active loop n:=n+ibo_next.expand_worship(v);end loop;return n;
end $fn$;
create function public.ibo_worship_create(p_title text,p_body text,p_location text,p_first date,p_last date,p_recurrence text,p_weekdays integer[],p_start time,p_end time) returns bigint language sql security invoker set search_path='' as $fn$ select ibo_next.worship_create(p_title,p_body,p_location,p_first,p_last,p_recurrence,p_weekdays,p_start,p_end) $fn$;
create function public.ibo_worship_list() returns setof ibo_next.worship_series language sql stable security invoker set search_path='' as $fn$ select * from ibo_next.worship_list() $fn$;
create function public.ibo_worship_cancel(p_id bigint) returns boolean language sql security invoker set search_path='' as $fn$ select ibo_next.worship_cancel(p_id) $fn$;
revoke all on function ibo_next.expand_worship(bigint),ibo_next.worship_refresh(),ibo_next.worship_create(text,text,text,date,date,text,integer[],time,time),ibo_next.worship_list(),ibo_next.worship_cancel(bigint),public.ibo_worship_create(text,text,text,date,date,text,integer[],time,time),public.ibo_worship_list(),public.ibo_worship_cancel(bigint) from public,anon,authenticated;
grant execute on function ibo_next.worship_create(text,text,text,date,date,text,integer[],time,time),ibo_next.worship_list(),ibo_next.worship_cancel(bigint),public.ibo_worship_create(text,text,text,date,date,text,integer[],time,time),public.ibo_worship_list(),public.ibo_worship_cancel(bigint) to authenticated;
commit;
