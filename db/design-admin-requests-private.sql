-- Candidate only: requires design-next-private.sql in isolated test environment.
begin;
create function ibo_next.actor_tier() returns text language sql stable security definer set search_path='' as $$
 select a.tier from ibo_next.accounts a join auth.sessions s on s.user_id=a.user_id
 where a.user_id=(select auth.uid()) and not a.blocked and s.id::text=(select auth.jwt()->>'session_id')
$$;
create function ibo_next.request_admin(p_target uuid,p_action text,p_reason text) returns bigint language plpgsql security definer set search_path='' as $$
declare v_actor uuid := auth.uid(); v_target ibo_next.accounts%rowtype; v_id bigint;
begin
 if coalesce(ibo_next.actor_tier(),'') not in ('admin','general') or v_actor=p_target then raise exception 'Acesso negado'; end if;
 select * into v_target from ibo_next.accounts where user_id=p_target for update;
 if not found or v_target.blocked or not coalesce((p_action='appoint' and v_target.tier='common') or (p_action='revoke' and v_target.tier='admin'),false) then raise exception 'Alvo inválido'; end if;
 insert into ibo_next.admin_requests(requester,target,action,expected_version,reason)
 values(v_actor,p_target,p_action,v_target.version,btrim(p_reason)) returning id into v_id;
 insert into ibo_next.audit(actor,action,subject) values(v_actor,'admin.request',v_id::text);
 insert into ibo_next.notifications(recipient,event_key,kind)
 select user_id,'admin-request:'||v_id,'admin_request' from ibo_next.accounts where tier='general' and not blocked;
 return v_id;
end $$;
create function ibo_next.decide_admin(p_id bigint,p_approve boolean,p_reason text) returns void language plpgsql security definer set search_path='' as $$
declare v_actor uuid:=auth.uid(); r ibo_next.admin_requests%rowtype; t ibo_next.accounts%rowtype; q ibo_next.accounts%rowtype;
begin
 -- Serialize privilege mutations; all future privilege endpoints must use this same lock.
 perform pg_catalog.pg_advisory_xact_lock(78260141);
 if ibo_next.actor_tier() is distinct from 'general' or p_approve is null then raise exception 'Acesso negado'; end if;
 select * into r from ibo_next.admin_requests where id=p_id for update;
 if not found or r.status<>'pending' or v_actor in(r.requester,r.target) then raise exception 'Solicitação inválida'; end if;
 select * into t from ibo_next.accounts where user_id=r.target for update;
 select * into q from ibo_next.accounts where user_id=r.requester for update;
 if p_approve then
 if t.blocked or q.blocked or q.tier not in ('admin','general') or t.version<>r.expected_version or not ((r.action='appoint' and t.tier='common') or (r.action='revoke' and t.tier='admin')) then raise exception 'Solicitação desatualizada'; end if;
 update ibo_next.accounts set tier=case when r.action='appoint' then 'admin' else 'common' end,version=version+1 where user_id=r.target;
 end if;
 update ibo_next.admin_requests set status=case when p_approve then 'approved' else 'rejected' end,decided_by=v_actor,decided_at=now(),decision_reason=btrim(p_reason) where id=p_id;
 insert into ibo_next.audit(actor,action,subject) values(v_actor,case when p_approve then 'admin.approve' else 'admin.reject' end,p_id::text);
 insert into ibo_next.notifications(recipient,event_key,kind) values(r.requester,'admin-decision:'||p_id,'admin_decision');
end $$;
revoke all on all functions in schema ibo_next from public,anon,authenticated;
-- No client grants. A reviewed server bridge and legacy protections are required before exposure.
commit;
