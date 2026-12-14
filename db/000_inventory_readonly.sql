-- Inventário somente leitura. Executar no SQL Editor do projeto da igreja.
-- Não retorna linhas cadastrais, senhas, tokens ou dados pessoais.
select table_schema,table_name,column_name,data_type,is_nullable
from information_schema.columns
where table_schema='public' order by table_name,ordinal_position;
select schemaname,tablename,policyname,permissive,roles,cmd,qual,with_check
from pg_policies where schemaname='public' order by tablename,policyname;
select n.nspname as schema,c.relname as tabela,c.relrowsecurity as rls,c.relforcerowsecurity as force_rls
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind in ('r','p') order by c.relname;
select n.nspname,p.proname,pg_get_function_identity_arguments(p.oid) as arguments,p.prosecdef
from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' order by p.proname;
select table_name,grantee,privilege_type from information_schema.role_table_grants
where table_schema='public' and grantee in ('anon','authenticated','PUBLIC') order by table_name,grantee,privilege_type;
select conrelid::regclass::text as tabela,conname,pg_get_constraintdef(oid) as definicao
from pg_constraint where connamespace='public'::regnamespace order by 1,2;
