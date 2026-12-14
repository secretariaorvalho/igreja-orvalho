-- Candidate bridge. Apply only after private schemas in isolated CI.
-- Public wrappers are invoker-only; no API access until explicit deployment grants.
begin;
create function public.ibo_my_member() returns table(member_id bigint,full_name text,birth_date date,phone text,email text,cell_name text,ministry text)
language sql stable security invoker set search_path='' as $$ select * from ibo_next.my_member() $$;
create function public.ibo_my_legend() returns table(legend_id bigint,full_name text,lgnd_number text,top text,top_date date,track text,city text,uf text,country text)
language sql stable security invoker set search_path='' as $$ select * from ibo_next.my_legend() $$;
create function public.ibo_my_served_tops() returns table(id bigint,top text,top_date date,track text,city text,uf text,country text)
language sql stable security invoker set search_path='' as $$ select t.id,t.top,t.top_date,t.track,t.city,t.uf,t.country from ibo_next.my_served_tops() t $$;
create function public.ibo_add_served_top(p_top text,p_date date,p_track text,p_city text,p_uf text,p_country text) returns bigint
language sql volatile security invoker set search_path='' as $$ select ibo_next.add_served_top(p_top,p_date,p_track,p_city,p_uf,p_country) $$;
create function public.ibo_my_prayer() returns table(direction text,full_name text)
language sql stable security invoker set search_path='' as $$ select * from ibo_next.my_prayer() $$;
create function public.ibo_member_birthdays(p_month integer) returns table(full_name text,day integer,month integer)
language sql stable security invoker set search_path='' as $$ select * from ibo_next.member_birthdays(p_month) $$;
create function public.ibo_legend_birthdays(p_month integer) returns table(full_name text,day integer,month integer)
language sql stable security invoker set search_path='' as $$ select * from ibo_next.legend_birthdays(p_month) $$;
create function public.ibo_my_notifications() returns table(id bigint,kind text,created_at timestamptz,read_at timestamptz)
language sql stable security invoker set search_path='' as $$ select * from ibo_next.my_notifications() $$;
create function public.ibo_read_notification(p_id bigint) returns boolean
language sql volatile security invoker set search_path='' as $$ select ibo_next.read_notification(p_id) $$;
do $$ declare f record; begin
 for f in select p.oid::regprocedure as sig from pg_proc p where pronamespace='public'::regnamespace and left(proname,4)='ibo_' loop
 execute format('revoke all on function %s from public,anon,authenticated',f.sig);
 end loop;
end $$;
commit;
