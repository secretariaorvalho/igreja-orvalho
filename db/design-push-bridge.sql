-- Apply only after isolated security tests pass; no dispatch capability.
begin;
create function public.ibo_register_push_device(p_endpoint text,p_key text,p_auth text)
returns boolean language sql security invoker set search_path='' as $$
 select ibo_next.register_push_device(p_endpoint,p_key,p_auth)
$$;
create function public.ibo_remove_push_device(p_endpoint text)
returns boolean language sql security invoker set search_path='' as $$
 select ibo_next.remove_push_device(p_endpoint)
$$;
revoke all on function public.ibo_register_push_device(text,text,text),public.ibo_remove_push_device(text) from public,anon,authenticated;
grant execute on function ibo_next.register_push_device(text,text,text),ibo_next.remove_push_device(text),public.ibo_register_push_device(text,text,text),public.ibo_remove_push_device(text) to authenticated;
commit;
