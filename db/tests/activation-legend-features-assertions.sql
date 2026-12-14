-- Final activation regression: all newly implemented Legendario RPCs remain
-- available to authenticated users after the production allowlist is applied.
-- CI synthetic database only; never run this file against production.
\set ON_ERROR_STOP on
-- Recreate a clean synthetic General administrator after earlier regression tests.
-- This file runs only in the isolated CI database; no production identity is touched.
delete from ibo_next.legacy_admin_sync where user_id in ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003');
delete from ibo_next.accounts where user_id in ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003');
alter table public.perfis disable trigger ibo_guard_legacy_admin;
delete from public.perfis where user_id in ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003');
insert into auth.users(id) values('97000000-0000-0000-0000-000000000001') on conflict do nothing;
insert into public.perfis(user_id,papel) values('97000000-0000-0000-0000-000000000001','admin');
alter table public.perfis enable trigger ibo_guard_legacy_admin;
insert into ibo_next.accounts(user_id,tier) values('97000000-0000-0000-0000-000000000001','general');
\i db/design-activation-allowlist.sql

do $test$
declare f text;
begin
 foreach f in array array[
  'public.ibo_legend_direct_access()',
  'public.ibo_legend_direct_list()',
  'public.ibo_legend_direct_save(bigint,jsonb)',
  'public.ibo_legend_role_list()',
  'public.ibo_legend_role_save(bigint,text,boolean)',
  'public.ibo_add_served_top_roles(text,date,date,text,text,text,text,text[])',
  'public.ibo_my_served_top_roles()',
  'public.ibo_edit_served_top(bigint,text,date,date,text,text,text,text,text[])',
  'public.ibo_delete_served_top(bigint)',
  'ibo_next.legend_direct_access()',
  'ibo_next.legend_direct_list()',
  'ibo_next.legend_direct_save(bigint,jsonb)',
  'ibo_next.legend_role_list()',
  'ibo_next.legend_role_save(bigint,text,boolean)',
  'ibo_next.add_served_top_roles(text,date,date,text,text,text,text,text[])',
  'ibo_next.my_served_top_roles()',
  'ibo_next.edit_served_top(bigint,text,date,date,text,text,text,text,text[])',
  'ibo_next.delete_served_top(bigint)'
 ] loop
  if not has_function_privilege('authenticated',f,'EXECUTE') then
   raise exception 'Authenticated activation grant missing: %',f;
  end if;
  if has_function_privilege('anon',f,'EXECUTE') then
   raise exception 'Anonymous activation grant found: %',f;
  end if;
 end loop;
 if has_table_privilege('authenticated','ibo_next.legend_role_catalog','SELECT') then
  raise exception 'Private role catalog table was exposed';
 end if;
 if has_schema_privilege('anon','ibo_next','USAGE') then
  raise exception 'Private schema exposed to anonymous role';
 end if;
end
$test$;

\i db/design-disable-new-api.sql

do $test$
begin
 if has_function_privilege('authenticated','public.ibo_legend_direct_save(bigint,jsonb)','EXECUTE')
    or has_schema_privilege('authenticated','ibo_next','USAGE') then
  raise exception 'Activation regression cleanup failed to disable API';
 end if;
end
$test$;
