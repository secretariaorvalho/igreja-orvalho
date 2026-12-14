-- CI only. These synthetic records are not production provisioning.
\set ON_ERROR_STOP on
-- Missing general must fail before granting access.
\set ON_ERROR_STOP off
\i db/design-activation-allowlist.sql
\set ON_ERROR_STOP on
rollback;
do $$ begin
 if has_function_privilege('authenticated','public.ibo_my_member()','EXECUTE') then raise exception 'Activation without general succeeded'; end if;
end $$;
insert into auth.users select ('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,3) i;
insert into auth.sessions select ('10000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,3) i;
alter table public.perfis disable trigger ibo_guard_legacy_admin;
insert into public.perfis select id,case right(id::text,1) when '1' then 'admin' when '2' then 'admin' else 'secretaria' end from auth.users;
alter table public.perfis enable trigger ibo_guard_legacy_admin;
insert into ibo_next.accounts(user_id,tier) select id,case right(id::text,1) when '1' then 'general' when '2' then 'admin' else 'common' end from auth.users;
-- Missing previous role must fail closed.
\set ON_ERROR_STOP off
\i db/design-activation-allowlist.sql
\set ON_ERROR_STOP on
rollback;
do $$ begin
 if has_function_privilege('authenticated','public.ibo_my_member()','EXECUTE') then raise exception 'Activation without previous role succeeded'; end if;
end $$;
insert into ibo_next.legacy_admin_sync values('00000000-0000-0000-0000-000000000002','secretaria');
\i db/design-activation-allowlist.sql
do $$ begin
 if not has_function_privilege('authenticated','public.ibo_my_member()','EXECUTE') then raise exception 'Activation failed'; end if;
 if has_function_privilege('anon','public.ibo_my_member()','EXECUTE') then raise exception 'Anonymous access granted'; end if;
 if has_table_privilege('authenticated','ibo_next.accounts','SELECT') then raise exception 'Private table exposed'; end if;
end $$;
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
select set_config('request.jwt.claims','{"session_id":"10000000-0000-0000-0000-000000000003"}',false);
do $$ begin
 if public.ibo_can_create_common_user() then raise exception 'Common user elevated'; end if;
 begin perform public.ibo_decide_admin(1,true,'Teste'); raise exception 'Common user approved'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end;
end $$;
reset role;
\i db/design-disable-new-api.sql
do $$ begin
 if has_function_privilege('authenticated','public.ibo_my_member()','EXECUTE') or has_schema_privilege('authenticated','ibo_next','USAGE') then raise exception 'Emergency shutdown failed'; end if;
 if (select count(*) from ibo_next.accounts)<>3 then raise exception 'Emergency shutdown lost data'; end if;
end $$;
