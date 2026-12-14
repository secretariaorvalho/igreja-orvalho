-- Candidate admin bridge. Remains unavailable to client roles.
begin;
create function public.ibo_list_admin_requests() returns table(id bigint,requester uuid,target uuid,action text,reason text,status text,created_at timestamptz,decision_reason text)
language sql stable security invoker set search_path='' as $$ select r.id,r.requester,r.target,r.action,r.reason,r.status,r.created_at,r.decision_reason from ibo_next.list_admin_requests() r $$;
create function public.ibo_request_admin(p_target uuid,p_action text,p_reason text) returns bigint
language sql volatile security invoker set search_path='' as $$ select ibo_next.request_admin(p_target,p_action,p_reason) $$;
create function public.ibo_decide_admin(p_id bigint,p_approve boolean,p_reason text) returns void
language sql volatile security invoker set search_path='' as $$ select ibo_next.decide_admin(p_id,p_approve,p_reason) $$;
revoke all on function public.ibo_list_admin_requests(),public.ibo_request_admin(uuid,text,text),public.ibo_decide_admin(bigint,boolean,text) from public,anon,authenticated;
commit;
