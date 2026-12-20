
-- Escala Inteligente: private data, server-side permission and scheduling.
create table ibo_next.schedule_roles(
 id bigint generated always as identity primary key, department text not null references public.ministerios(nome) on update cascade,
 name text not null check(length(btrim(name)) between 1 and 80), general_role boolean not null default false,
 unique(department,name));
create table ibo_next.schedule_role_members(
 role_id bigint references ibo_next.schedule_roles(id) on delete cascade, member_id bigint references public.membros(id) on delete cascade,
 primary key(role_id,member_id));
create table ibo_next.schedule_periods(
 id bigint generated always as identity primary key, department text not null references public.ministerios(nome) on update cascade,
 first_day date not null,last_day date not null, state text not null default 'planning' check(state in ('planning','collecting','draft','published')),
 created_by uuid not null references ibo_next.accounts(user_id), created_at timestamptz not null default now(),
 check(last_day>=first_day and last_day-first_day<=62));
create index schedule_periods_dept on ibo_next.schedule_periods(department,first_day,last_day);
create table ibo_next.schedule_needs(
 id bigint generated always as identity primary key, period_id bigint not null references ibo_next.schedule_periods(id) on delete cascade,
 event_id bigint not null references ibo_next.content_items(id),role_id bigint not null references ibo_next.schedule_roles(id),
 quantity integer not null check(quantity between 1 and 30),unique(period_id,event_id,role_id));
create table ibo_next.schedule_availability(
 period_id bigint references ibo_next.schedule_periods(id) on delete cascade,event_id bigint references ibo_next.content_items(id),member_id bigint references public.membros(id),
 available boolean not null,updated_at timestamptz not null default now(),primary key(period_id,event_id,member_id));
create table ibo_next.schedule_assignments(
 need_id bigint references ibo_next.schedule_needs(id) on delete cascade,slot integer check(slot between 1 and 30),member_id bigint not null references public.membros(id),
 primary key(need_id,slot));
create index schedule_assignments_member on ibo_next.schedule_assignments(member_id);
create table ibo_next.schedule_covers(
 id bigint generated always as identity primary key,need_id bigint not null,slot integer not null,requester bigint not null references public.membros(id),
 accepted_by bigint references public.membros(id),state text not null default 'open' check(state in ('open','accepted','cancelled')),
 created_at timestamptz not null default now(),resolved_at timestamptz,
 foreign key(need_id,slot) references ibo_next.schedule_assignments(need_id,slot) on delete cascade);
create unique index schedule_one_open_cover on ibo_next.schedule_covers(need_id,slot) where state='open';
do $$ declare t text; begin foreach t in array array['schedule_roles','schedule_role_members','schedule_periods','schedule_needs','schedule_availability','schedule_assignments','schedule_covers'] loop
 execute format('alter table ibo_next.%I enable row level security',t);
 execute format('revoke all on ibo_next.%I from public,anon,authenticated',t);
 end loop; end $$;
create function ibo_next.schedule_member(p_member bigint,p_dept text) returns boolean language sql stable security definer set search_path='' as $$
 select p_dept<>'Nenhum' and exists(select 1 from public.ministerios d where d.nome=p_dept) and exists(select 1 from public.membros m where m.id=p_member and m.situacao='Ativo' and m.excluido_em is null and (m.ministerio=p_dept or exists(select 1 from public.membro_ministerios mm where mm.membro_id=m.id and mm.ministerio=p_dept)))
$$;
create function ibo_next.schedule_my_member(p_dept text) returns bigint language sql stable security definer set search_path='' as $$
 select ml.member_id from ibo_next.member_links ml where ml.user_id=auth.uid() and ibo_next.actor_tier() is not null and ibo_next.schedule_member(ml.member_id,p_dept)
$$;
create function ibo_next.schedule_eligible(p_member bigint,p_role bigint) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from ibo_next.schedule_roles r where r.id=p_role and ibo_next.schedule_member(p_member,r.department) and (r.general_role or exists(select 1 from ibo_next.schedule_role_members rm where rm.role_id=r.id and rm.member_id=p_member)))
$$;
create function ibo_next.schedule_valid_event(p_event bigint,p_period bigint) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from ibo_next.content_items e join ibo_next.schedule_periods p on p.id=p_period where e.id=p_event and e.kind='event' and e.audience='church' and e.state='published' and (e.worship_type_id is not null or e.worship_series_id is not null or e.worship_origin is not null) and (e.starts_at at time zone 'America/Sao_Paulo')::date between p.first_day and p.last_day)
$$;
create function ibo_next.schedule_conflict(p_member bigint,p_event bigint,p_period bigint,p_need bigint default null,p_slot integer default null) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from ibo_next.schedule_assignments a join ibo_next.schedule_needs n on n.id=a.need_id join ibo_next.schedule_periods p on p.id=n.period_id join ibo_next.content_items e on e.id=n.event_id join ibo_next.content_items target on target.id=p_event
 where a.member_id=p_member and (p.state='published' or p.id=p_period)
 and not (a.need_id is not distinct from p_need and a.slot is not distinct from p_slot)
 and e.starts_at<coalesce(target.ends_at,target.starts_at+interval '2 hours') and target.starts_at<coalesce(e.ends_at,e.starts_at+interval '2 hours'))
$$;
create function ibo_next.schedule_rest_warning(p_member bigint,p_event bigint,p_period bigint,p_need bigint default null,p_slot integer default null) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from ibo_next.schedule_assignments a join ibo_next.schedule_needs n on n.id=a.need_id join ibo_next.schedule_periods p on p.id=n.period_id join ibo_next.content_items e on e.id=n.event_id join ibo_next.content_items target on target.id=p_event
 where a.member_id=p_member and (p.state='published' or p.id=p_period) and not(a.need_id is not distinct from p_need and a.slot is not distinct from p_slot)
 and (abs((e.starts_at at time zone 'America/Sao_Paulo')::date-(target.starts_at at time zone 'America/Sao_Paulo')::date)<=2 or
 (e.id<>target.id and abs(extract(epoch from e.starts_at-target.starts_at))<=7*86400 and not exists(select 1 from ibo_next.content_items mid where mid.kind='event' and mid.audience='church' and mid.state='published' and (mid.worship_type_id is not null or mid.worship_series_id is not null or mid.worship_origin is not null) and mid.starts_at>least(e.starts_at,target.starts_at) and mid.starts_at<greatest(e.starts_at,target.starts_at)))))
$$;
-- Lower score means less recent load, better rest and less repetition of the same weekday.
create function ibo_next.schedule_score(p_member bigint,p_event bigint,p_period bigint) returns bigint language sql stable security definer set search_path='' as $$
 select (case when ibo_next.schedule_rest_warning(p_member,p_event,p_period) then 10000 else 0 end)::bigint +
 coalesce((select count(*)*100+count(*) filter(where extract(dow from e.starts_at at time zone 'America/Sao_Paulo')=extract(dow from target.starts_at at time zone 'America/Sao_Paulo'))*35
 from ibo_next.schedule_assignments a join ibo_next.schedule_needs n on n.id=a.need_id join ibo_next.schedule_periods p on p.id=n.period_id join ibo_next.content_items e on e.id=n.event_id join ibo_next.content_items target on target.id=p_event
 where a.member_id=p_member and (p.id=p_period or p.state='published') and e.starts_at between target.starts_at-interval '60 days' and target.starts_at+interval '31 days'),0)
$$;
create function ibo_next.schedule_snapshot(p_department text,p_manage boolean,p_period bigint default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_member bigint:=ibo_next.schedule_my_member(p_department); v_mgr boolean:=coalesce(p_manage,false) and ibo_next.training_manage(p_department); v_p ibo_next.schedule_periods%rowtype;
begin
 if auth.uid() is null or ibo_next.actor_tier() is null or (v_member is null and not v_mgr) then raise exception 'Acesso negado';end if;
 if p_period is not null then select * into v_p from ibo_next.schedule_periods where id=p_period and department=p_department and (v_mgr or state<>'planning');if not found then raise exception 'Período indisponível';end if;end if;
 return jsonb_build_object('member_id',v_member,'manager',v_mgr,
 'periods',coalesce((select jsonb_agg(to_jsonb(p) - 'created_by' - 'created_at' order by p.first_day desc) from ibo_next.schedule_periods p where p.department=p_department and (v_mgr or p.state<>'planning') and p.last_day>=current_date-90),'[]'),
 'roles',case when v_mgr then coalesce((select jsonb_agg(to_jsonb(r) order by r.name) from ibo_next.schedule_roles r where r.department=p_department),'[]') else '[]'::jsonb end,
 'members',case when v_mgr then coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'name',m.nome,'roles',coalesce((select jsonb_agg(rm.role_id) from ibo_next.schedule_role_members rm join ibo_next.schedule_roles r on r.id=rm.role_id where r.department=p_department and rm.member_id=m.id),'[]')) order by m.nome) from public.membros m where ibo_next.schedule_member(m.id,p_department)),'[]') else '[]'::jsonb end,
 'events',coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'title',e.title,'starts_at',e.starts_at,'ends_at',e.ends_at) order by e.starts_at) from ibo_next.content_items e where p_period is not null and ibo_next.schedule_valid_event(e.id,p_period) and (v_mgr or exists(select 1 from ibo_next.schedule_needs n where n.period_id=p_period and n.event_id=e.id))),'[]'),
 'needs',coalesce((select jsonb_agg(jsonb_build_object('id',n.id,'event_id',n.event_id,'role_id',r.id,'role',r.name,'quantity',n.quantity,'valid_event',ibo_next.schedule_valid_event(n.event_id,p_period)) order by n.event_id,r.name) from ibo_next.schedule_needs n join ibo_next.schedule_roles r on r.id=n.role_id where n.period_id=p_period),'[]'),
 'availability',coalesce((select jsonb_agg(jsonb_build_object('event_id',av.event_id,'member_id',av.member_id,'available',av.available)) from ibo_next.schedule_availability av where av.period_id=p_period and (v_mgr or av.member_id=v_member)),'[]'),
 'assignments',coalesce((select jsonb_agg(jsonb_build_object('need_id',a.need_id,'slot',a.slot,'member_id',a.member_id,'name',m.nome,'rest_warning',case when v_mgr or a.member_id=v_member then ibo_next.schedule_rest_warning(a.member_id,n.event_id,p_period,a.need_id,a.slot) else false end)) from ibo_next.schedule_assignments a join ibo_next.schedule_needs n on n.id=a.need_id join public.membros m on m.id=a.member_id where n.period_id=p_period and (v_mgr or v_p.state='published')),'[]'),
 'covers',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'need_id',c.need_id,'slot',c.slot,'requester',c.requester,'requester_name',m.nome,'accepted_by',c.accepted_by,'state',c.state,'can_accept',c.state='open' and v_member is not null and v_member<>c.requester and ibo_next.schedule_eligible(v_member,n.role_id) and not ibo_next.schedule_conflict(v_member,n.event_id,p_period) and ibo_next.schedule_valid_event(n.event_id,p_period) and e.starts_at>now(),'rest_warning',case when v_member is not null then ibo_next.schedule_rest_warning(v_member,n.event_id,p_period) else false end)) from ibo_next.schedule_covers c join ibo_next.schedule_needs n on n.id=c.need_id join public.membros m on m.id=c.requester join ibo_next.content_items e on e.id=n.event_id where n.period_id=p_period and (v_mgr or c.requester=v_member or c.accepted_by=v_member or (v_p.state='published' and c.state='open' and ibo_next.schedule_eligible(v_member,n.role_id)))),'[]'));
end $$;

create function ibo_next.schedule_notify(p_dept text,p_key text,p_member bigint default null,p_role bigint default null,p_exclude bigint default null) returns void language sql security definer set search_path='' as $$
 insert into ibo_next.notifications(recipient,event_key,kind)
 select ml.user_id,p_key,'church_schedule' from ibo_next.member_links ml join ibo_next.accounts a on a.user_id=ml.user_id and not a.blocked
 where ibo_next.schedule_member(ml.member_id,p_dept) and (p_member is null or ml.member_id=p_member) and (p_role is null or ibo_next.schedule_eligible(ml.member_id,p_role)) and (p_exclude is null or ml.member_id<>p_exclude)
 on conflict do nothing
$$;
create function ibo_next.schedule_action(p_department text,p_action text,p_data jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare v_mgr boolean:=ibo_next.training_manage(p_department); v_me bigint:=ibo_next.schedule_my_member(p_department);
 v_pid bigint:=nullif(p_data->>'period_id','')::bigint; v_role bigint:=nullif(p_data->>'role_id','')::bigint; v_event bigint:=nullif(p_data->>'event_id','')::bigint;
 v_need bigint:=nullif(p_data->>'need_id','')::bigint; v_slot integer:=nullif(p_data->>'slot','')::integer; v_target bigint:=nullif(p_data->>'member_id','')::bigint;
 v_p ibo_next.schedule_periods%rowtype; v_n ibo_next.schedule_needs%rowtype; v_c ibo_next.schedule_covers%rowtype; v_r record; i integer; v_start date; v_end date; v_qty integer; v_id bigint; v_count integer; v_action_key text;
begin
 if auth.uid() is null or ibo_next.actor_tier() is null or (not coalesce(v_mgr,false) and v_me is null) then raise exception 'Acesso negado';end if;
 perform pg_advisory_xact_lock(169,488);
 if p_action in ('role','qualify','create_period','need','open','reopen','generate','assign','publish') and not coalesce(v_mgr,false) then raise exception 'Acesso negado';end if;
 if p_action='role' then
 if lower(btrim(p_data->>'name'))='serviço geral' then raise exception 'Função reservada';end if;
 insert into ibo_next.schedule_roles(department,name) values(p_department,btrim(p_data->>'name')) returning id into v_id;
 elsif p_action='qualify' then
 if not exists(select 1 from ibo_next.schedule_roles r where r.id=v_role and r.department=p_department and not r.general_role) or not ibo_next.schedule_member(v_target,p_department) then raise exception 'Função ou membro inválido';end if;
 if (p_data->>'enabled')::boolean then insert into ibo_next.schedule_role_members values(v_role,v_target) on conflict do nothing;else delete from ibo_next.schedule_role_members where role_id=v_role and member_id=v_target;end if;
 elsif p_action='create_period' then
 v_start:=(p_data->>'first_day')::date;v_end:=(p_data->>'last_day')::date;
 if v_start is null or v_end is null or v_end<current_date or v_end<v_start or v_end-v_start>62 then raise exception 'Período inválido';end if;
 if exists(select 1 from ibo_next.schedule_periods p where p.department=p_department and p.first_day<=v_end and p.last_day>=v_start) then raise exception 'Já existe período sobreposto';end if;
 insert into ibo_next.schedule_roles(department,name,general_role) values(p_department,'Serviço geral',true) on conflict do nothing;
 insert into ibo_next.schedule_periods(department,first_day,last_day,created_by) values(p_department,v_start,v_end,auth.uid()) returning id into v_pid;v_id:=v_pid;
 else
 select * into v_p from ibo_next.schedule_periods where id=v_pid and department=p_department for update;
 if not found then raise exception 'Período indisponível';end if;
 if p_action='need' then
 v_qty:=(p_data->>'quantity')::integer;
 if v_p.state<>'planning' or (v_qty<>0 and (not ibo_next.schedule_valid_event(v_event,v_pid) or not exists(select 1 from ibo_next.content_items e where e.id=v_event and e.starts_at>now()))) or not exists(select 1 from ibo_next.schedule_roles r where r.id=v_role and r.department=p_department) or v_qty is null or v_qty not between 0 and 30 then raise exception 'Vaga inválida';end if;
 if v_qty=0 then delete from ibo_next.schedule_needs where period_id=v_pid and event_id=v_event and role_id=v_role;
 else insert into ibo_next.schedule_needs(period_id,event_id,role_id,quantity) values(v_pid,v_event,v_role,v_qty) on conflict(period_id,event_id,role_id) do update set quantity=excluded.quantity;end if;
 elsif p_action='open' then
 if v_p.state<>'planning' or not exists(select 1 from ibo_next.schedule_needs where period_id=v_pid) or exists(select 1 from ibo_next.schedule_needs n join ibo_next.content_items e on e.id=n.event_id where n.period_id=v_pid and (not ibo_next.schedule_valid_event(n.event_id,v_pid) or e.starts_at<=now())) then raise exception 'Configure cultos futuros antes de abrir';end if;
 update ibo_next.schedule_periods set state='collecting' where id=v_pid;
 perform ibo_next.schedule_notify(p_department,'schedule:availability:'||v_pid);
 elsif p_action='reopen' then
 if v_p.state not in ('draft','collecting') then raise exception 'Período indisponível';end if;
 delete from ibo_next.schedule_assignments a using ibo_next.schedule_needs n where a.need_id=n.id and n.period_id=v_pid;
 update ibo_next.schedule_periods set state='planning' where id=v_pid;
 elsif p_action='availability' then
 if v_p.state<>'collecting' or v_me is null or jsonb_typeof(p_data->'dates') is distinct from 'object' then raise exception 'Disponibilidade fechada';end if;
 for v_r in select key,value from jsonb_each(p_data->'dates') loop
 if jsonb_typeof(v_r.value)<>'boolean' or not exists(select 1 from ibo_next.schedule_needs n join ibo_next.content_items e on e.id=n.event_id where n.period_id=v_pid and n.event_id=v_r.key::bigint and e.starts_at>now() and ibo_next.schedule_valid_event(n.event_id,v_pid)) then raise exception 'Data inválida';end if;
 insert into ibo_next.schedule_availability(period_id,event_id,member_id,available) values(v_pid,v_r.key::bigint,v_me,(v_r.value::text)::boolean) on conflict(period_id,event_id,member_id) do update set available=excluded.available,updated_at=now();
 end loop;
 elsif p_action='generate' then
 if v_p.state not in ('collecting','draft') then raise exception 'Abra a disponibilidade primeiro';end if;
 delete from ibo_next.schedule_assignments a using ibo_next.schedule_needs n where a.need_id=n.id and n.period_id=v_pid;
 -- Scarce slots first; prefer balanced, rested, available candidates.
 for v_r in select n.*,e.starts_at,(select count(*) from ibo_next.schedule_availability av where av.period_id=v_pid and av.event_id=n.event_id and av.available and ibo_next.schedule_eligible(av.member_id,n.role_id))::numeric/n.quantity as scarcity
 from ibo_next.schedule_needs n join ibo_next.content_items e on e.id=n.event_id where n.period_id=v_pid and e.starts_at>now() and ibo_next.schedule_valid_event(n.event_id,v_pid)
 order by scarcity,e.starts_at,n.id loop
 for i in 1..v_r.quantity loop
 v_target:=null;
 select av.member_id into v_target from ibo_next.schedule_availability av where av.period_id=v_pid and av.event_id=v_r.event_id and av.available and ibo_next.schedule_eligible(av.member_id,v_r.role_id) and not ibo_next.schedule_conflict(av.member_id,v_r.event_id,v_pid)
 order by ibo_next.schedule_score(av.member_id,v_r.event_id,v_pid),av.member_id limit 1;
 if v_target is not null then insert into ibo_next.schedule_assignments values(v_r.id,i,v_target);end if;
 end loop;end loop;
 update ibo_next.schedule_periods set state='draft' where id=v_pid;
 elsif p_action='assign' then
 select * into v_n from ibo_next.schedule_needs where id=v_need and period_id=v_pid;
 if not found or v_p.state<>'draft' or v_slot is null or v_slot not between 1 and v_n.quantity or not ibo_next.schedule_valid_event(v_n.event_id,v_pid) then raise exception 'Vaga inválida';end if;
 if v_target is null then delete from ibo_next.schedule_assignments where need_id=v_need and slot=v_slot;
 else
 if not ibo_next.schedule_eligible(v_target,v_n.role_id) or ibo_next.schedule_conflict(v_target,v_n.event_id,v_pid,v_need,v_slot) or not exists(select 1 from ibo_next.schedule_availability av where av.period_id=v_pid and av.event_id=v_n.event_id and av.member_id=v_target and av.available) or not exists(select 1 from ibo_next.content_items e where e.id=v_n.event_id and e.starts_at>now()) then raise exception 'Membro indisponível, não habilitado ou com conflito';end if;
 insert into ibo_next.schedule_assignments values(v_need,v_slot,v_target) on conflict(need_id,slot) do update set member_id=excluded.member_id;
 end if;
 elsif p_action='publish' then
 if v_p.state<>'draft' or exists(select 1 from ibo_next.schedule_needs n join ibo_next.content_items e on e.id=n.event_id where n.period_id=v_pid and (not ibo_next.schedule_valid_event(n.event_id,v_pid) or e.starts_at<=now())) then raise exception 'Revise cultos alterados ou passados';end if;
 if exists(select 1 from ibo_next.schedule_assignments a join ibo_next.schedule_needs n on n.id=a.need_id where n.period_id=v_pid and (not ibo_next.schedule_eligible(a.member_id,n.role_id) or ibo_next.schedule_conflict(a.member_id,n.event_id,v_pid,a.need_id,a.slot) or not exists(select 1 from ibo_next.schedule_availability av where av.period_id=v_pid and av.event_id=n.event_id and av.member_id=a.member_id and av.available))) then raise exception 'Revise conflitos e habilitações';end if;
 select coalesce(sum(n.quantity),0)-(select count(*) from ibo_next.schedule_assignments a join ibo_next.schedule_needs sn on sn.id=a.need_id where sn.period_id=v_pid) into v_count from ibo_next.schedule_needs n where n.period_id=v_pid;
 if v_count>0 and not coalesce((p_data->>'allow_vacancies')::boolean,false) then raise exception 'Há vagas descobertas';end if;
 update ibo_next.schedule_periods set state='published' where id=v_pid;
 perform ibo_next.schedule_notify(p_department,'schedule:published:'||v_pid);
 elsif p_action='cover_request' then
 select * into v_n from ibo_next.schedule_needs where id=v_need and period_id=v_pid;
 if not found or v_p.state<>'published' or v_me is null or not ibo_next.schedule_valid_event(v_n.event_id,v_pid) or not exists(select 1 from ibo_next.content_items e where e.id=v_n.event_id and e.starts_at>now()) or not exists(select 1 from ibo_next.schedule_assignments a where a.need_id=v_need and a.slot=v_slot and a.member_id=v_me) then raise exception 'Escala ou solicitação indisponível';end if;
 insert into ibo_next.schedule_covers(need_id,slot,requester) values(v_need,v_slot,v_me) returning id into v_id;
 perform ibo_next.schedule_notify(p_department,'schedule:cover:'||v_id,null,v_n.role_id,v_me);
 elsif p_action in ('cover_accept','cover_cancel') then
 select c.* into v_c from ibo_next.schedule_covers c join ibo_next.schedule_needs n on n.id=c.need_id where c.id=(p_data->>'cover_id')::bigint and n.period_id=v_pid for update of c;
 if not found or v_c.state<>'open' or v_p.state<>'published' then raise exception 'Cobertura indisponível';end if;
 select * into v_n from ibo_next.schedule_needs where id=v_c.need_id;
 if p_action='cover_cancel' then
 if v_me is distinct from v_c.requester and not coalesce(v_mgr,false) then raise exception 'Acesso negado';end if;
 update ibo_next.schedule_covers set state='cancelled',resolved_at=now() where id=v_c.id;
 else
 if v_me is null or v_me=v_c.requester or not ibo_next.schedule_eligible(v_me,v_n.role_id) or ibo_next.schedule_conflict(v_me,v_n.event_id,v_pid) or not ibo_next.schedule_valid_event(v_n.event_id,v_pid) or not exists(select 1 from ibo_next.content_items e where e.id=v_n.event_id and e.starts_at>now()) or not exists(select 1 from ibo_next.schedule_assignments a where a.need_id=v_c.need_id and a.slot=v_c.slot and a.member_id=v_c.requester) then raise exception 'Você não pode assumir esta vaga';end if;
 insert into ibo_next.schedule_availability(period_id,event_id,member_id,available) values(v_pid,v_n.event_id,v_me,true) on conflict(period_id,event_id,member_id) do update set available=true,updated_at=now();
 -- Coverage replaces the original assignment, retaining the history in the request.
 update ibo_next.schedule_assignments set member_id=v_me where need_id=v_c.need_id and slot=v_c.slot;
 update ibo_next.schedule_covers set state='accepted',accepted_by=v_me,resolved_at=now() where id=v_c.id;
 perform ibo_next.schedule_notify(p_department,'schedule:covered:'||v_c.id,v_c.requester);
 insert into ibo_next.notifications(recipient,event_key,kind) select a.user_id,'schedule:covered:'||v_c.id,'church_schedule' from ibo_next.accounts a where not a.blocked and (a.tier in ('admin','general') or exists(select 1 from ibo_next.assignments x where x.user_id=a.user_id and x.profile_code='jornada') or exists(select 1 from ibo_next.member_links ml join public.ministerios d on d.nome=p_department where ml.user_id=a.user_id and ml.member_id in(d.lider_id,d.vice_lider_id))) on conflict do nothing;
 end if;
 else raise exception 'Operação inválida';end if;
 end if;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'schedule.'||p_action,p_department||':'||coalesce(v_pid::text,v_id::text,'config'));
 return jsonb_build_object('ok',true,'id',v_id,'period_id',v_pid);
end $$;
alter table ibo_next.notifications drop constraint notifications_kind_check;
alter table ibo_next.notifications add constraint notifications_kind_check check(kind in ('admin_request','admin_decision','prayer_changed','church_news','church_event','legend_news','legend_event','personal','church_birthday','legend_birthday','church_devotional','legend_devotional','church_prayer_reminder','legend_prayer_reminder','church_training','church_schedule'));
create function public.ibo_schedule_snapshot(p_department text,p_manage boolean,p_period bigint default null) returns jsonb language sql stable security invoker set search_path='' as $$ select ibo_next.schedule_snapshot(p_department,p_manage,p_period) $$;
create function public.ibo_schedule_action(p_department text,p_action text,p_data jsonb default '{}') returns jsonb language sql security invoker set search_path='' as $$ select ibo_next.schedule_action(p_department,p_action,p_data) $$;
do $$ declare f record; begin for f in select p.oid::regprocedure as sig from pg_proc p where p.pronamespace='ibo_next'::regnamespace and p.proname like 'schedule\_%' escape '\' loop execute format('revoke all on function %s from public,anon,authenticated',f.sig);end loop;end $$;
revoke all on function public.ibo_schedule_snapshot(text,boolean,bigint),public.ibo_schedule_action(text,text,jsonb) from public,anon,authenticated;
grant execute on function ibo_next.schedule_snapshot(text,boolean,bigint),ibo_next.schedule_action(text,text,jsonb),public.ibo_schedule_snapshot(text,boolean,bigint),public.ibo_schedule_action(text,text,jsonb) to authenticated;
