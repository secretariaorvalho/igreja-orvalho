-- Candidate only. Keep inaccessible until isolated security tests pass.
begin;
create function public.ibo_register_push_device(p_endpoint text,p_key text,p_auth text)
returns boolean language sql security definer set search_path='' as $$
 select ibo_next.register_push_device(p_endpoint,p_key,p_auth)
$$;
create function public.ibo_remove_push_device(p_endpoint text)
returns boolean language sql security definer set search_path='' as $$
 select ibo_next.remove_push_device(p_endpoint)
$$;
revoke all on function public.ibo_register_push_device(text,text,text),public.ibo_remove_push_device(text) from public,anon,authenticated;
commit;
