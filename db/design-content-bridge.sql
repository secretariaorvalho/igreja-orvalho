-- Disabled bridge, no client grants.
begin;
create function public.ibo_list_content(p_audience text,p_kind text) returns table(id bigint,kind text,title text,body text,starts_at timestamptz,ends_at timestamptz,location text,registration_open boolean,registered boolean)
language sql stable security invoker set search_path='' as $$ select * from ibo_next.list_content(p_audience,p_kind) $$;
create function public.ibo_register_event(p_id bigint,p_cancel boolean default false) returns boolean
language sql volatile security invoker set search_path='' as $$ select ibo_next.register_event(p_id,p_cancel) $$;
revoke all on function public.ibo_list_content(text,text),public.ibo_register_event(bigint,boolean) from public,anon,authenticated;
commit;
