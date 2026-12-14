-- Separate direct decisions preserve separation of duties for requests.
create table ibo_next.direct_admin_decisions (
 id bigint generated always as identity primary key,
 actor uuid not null references ibo_next.accounts(user_id),
 target uuid not null references ibo_next.accounts(user_id),
 action text not null check(action in ('appoint','revoke')),
 reason text not null check(length(btrim(reason)) between 1 and 1000),
 created_at timestamptz not null default now(),
 check(actor<>target)
);
alter table ibo_next.direct_admin_decisions enable row level security;
revoke all on ibo_next.direct_admin_decisions from public,anon,authenticated,service_role;
revoke all on sequence ibo_next.direct_admin_decisions_id_seq from public,anon,authenticated,service_role;
create function ibo_next.direct_admin_decision(p_target uuid,p_action text,p_reason text) returns bigint
language plpgsql security definer set search_path='' as $$
declare actor_id uuid:=auth.uid(); t ibo_next.accounts%rowtype; decision_id bigint;
begin
 perform pg_catalog.pg_advisory_xact_lock(78260141);
 if ibo_next.actor_tier() is distinct from 'general' or actor_id is null or p_target is null or actor_id=p_target then raise exception 'Acesso negado'; end if;
 if p_reason is null or length(btrim(p_reason)) not between 1 and 1000 then raise exception 'Justificativa obrigatória'; end if;
 select * into t from ibo_next.accounts where user_id=p_target for update;
 if not found or t.blocked or not coalesce((p_action='appoint' and t.tier='common') or (p_action='revoke' and t.tier='admin'),false) then raise exception 'Alvo inválido'; end if;
 if exists(select 1 from ibo_next.admin_requests where target=p_target and status='pending') then raise exception 'Existe solicitação pendente para este usuário'; end if;
 update ibo_next.accounts set tier=case when p_action='appoint' then 'admin' else 'common' end,version=version+1 where user_id=p_target;
 insert into ibo_next.direct_admin_decisions(actor,target,action,reason) values(actor_id,p_target,p_action,btrim(p_reason)) returning id into decision_id;
 insert into ibo_next.audit(actor,action,subject) values(actor_id,'admin.direct.'||p_action,decision_id::text);
 insert into ibo_next.notifications(recipient,event_key,kind) values(p_target,'admin-direct:'||decision_id,'admin_decision');
 return decision_id;
end $$;
create function public.ibo_direct_admin_decision(p_target uuid,p_action text,p_reason text) returns bigint
language sql security invoker set search_path='' as $$ select ibo_next.direct_admin_decision(p_target,p_action,p_reason) $$;
revoke all on function ibo_next.direct_admin_decision(uuid,text,text),public.ibo_direct_admin_decision(uuid,text,text) from public,anon,authenticated,service_role;
-- Activation only after isolated tests pass.
