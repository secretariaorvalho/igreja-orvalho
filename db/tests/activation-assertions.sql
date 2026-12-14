-- CI only. Synthetic identities seed the admin-flow tests; never production.
\set ON_ERROR_STOP on
insert into auth.users select ('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,3) i;
insert into auth.sessions select ('10000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,3) i;
alter table public.perfis disable trigger ibo_guard_legacy_admin;
insert into public.perfis(user_id,papel)
select id,case right(id::text,1) when '1' then 'admin' when '2' then 'admin' else 'secretaria' end
from auth.users where id in ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003');
alter table public.perfis enable trigger ibo_guard_legacy_admin;
insert into ibo_next.accounts(user_id,tier)
select id,case right(id::text,1) when '1' then 'general' when '2' then 'admin' else 'common' end
from auth.users where id in ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003');
insert into ibo_next.legacy_admin_sync values('00000000-0000-0000-0000-000000000002','secretaria');
-- Keep the new API disabled until the final, post-schema activation regression.
\i db/design-disable-new-api.sql
do $$ begin
 if has_function_privilege('authenticated','public.ibo_my_member()','EXECUTE')
    or has_schema_privilege('authenticated','ibo_next','USAGE') then
  raise exception 'New API must remain disabled before final activation';
 end if;
 if (select count(*) from ibo_next.accounts where user_id in ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003'))<>3 then
  raise exception 'Synthetic activation fixtures missing';
 end if;
end $$;
