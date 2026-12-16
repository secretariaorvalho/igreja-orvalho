-- Reversão de db/design-member-merge.sql.
-- Remove as funções. A tabela ibo_next.member_merges só é removida se estiver vazia; havendo mesclas registradas,
-- ela é mantida (sem acesso para authenticated) para preservar o histórico. Mesclas já feitas NÃO são desfeitas por este arquivo.
begin;
select pg_catalog.pg_advisory_xact_lock(78260143);
drop function if exists public.ibo_member_merge_can();
drop function if exists public.ibo_member_merge_suggestions();
drop function if exists public.ibo_member_merge_search(text);
drop function if exists public.ibo_member_merge_preview(bigint,bigint);
drop function if exists public.ibo_member_merge(bigint,bigint,text);
drop function if exists public.ibo_member_merge_history();
drop function if exists ibo_next.member_merge_can();
drop function if exists ibo_next.member_merge_suggestions();
drop function if exists ibo_next.member_merge_search(text);
drop function if exists ibo_next.member_merge_preview(bigint,bigint);
drop function if exists ibo_next.member_merge(bigint,bigint,text);
drop function if exists ibo_next.member_merge_history();
drop function if exists ibo_next.member_merge_fill_columns();
do $$ begin
 if to_regclass('ibo_next.member_merges') is not null and not exists(select 1 from ibo_next.member_merges) then drop table ibo_next.member_merges; end if;
end $$;
commit;
