-- Return only the caller's effective tier, checked against the active session.
create function public.ibo_my_access_tier() returns text
language sql stable security invoker set search_path='' as $$ select ibo_next.actor_tier() $$;
revoke all on function public.ibo_my_access_tier() from public,anon,authenticated,service_role;
grant execute on function public.ibo_my_access_tier() to authenticated;
