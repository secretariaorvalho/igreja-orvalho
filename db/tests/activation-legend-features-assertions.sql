-- Final activation regression: all newly implemented Legendario RPCs remain
-- available to authenticated users after the production allowlist is applied.
-- CI synthetic database only; never run this file against production.
\\set ON_ERROR_STOP on
\\i db/design-activation-allowlist.sql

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

\\i db/design-disable-new-api.sql

do $test$
begin
 if has_function_privilege('authenticated','public.ibo_legend_direct_save(bigint,jsonb)','EXECUTE')
    or has_schema_privilege('authenticated','ibo_next','USAGE') then
  raise exception 'Activation regression cleanup failed to disable API';
 end if;
end
$test$;
