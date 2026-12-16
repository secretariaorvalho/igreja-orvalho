-- CI only. Identidades e dados sintéticos; nunca executar em produção. Tudo é desfeito no rollback final.
-- Pré-requisito: db/design-member-merge.sql aplicado e fixture/stubs legados do workflow.
\set ON_ERROR_STOP on
begin;
grant usage on schema ibo_next to authenticated;
grant execute on function ibo_next.actor_tier() to authenticated;
grant select on public.membros to authenticated;
alter table public.membros add column if not exists observacoes text;
alter table public.membros add column if not exists discipulador_id bigint references public.membros(id) on delete set null;
alter table public.ministerios add constraint t_merge_fk foreign key(lider_id) references public.membros(id) on delete set null;

create function public.t_as_user(n int) returns void language plpgsql as $$
begin
 reset role;
 perform set_config('request.jwt.claim.sub','c6000000-0000-0000-0000-'||lpad(n::text,12,'0'),true);
 perform set_config('request.jwt.claims',json_build_object('session_id','d6000000-0000-0000-0000-'||lpad(n::text,12,'0'))::text,true);
 set local role authenticated;
end $$;
create function public.t_expect_err(p_sql text,p_msg text) returns void language plpgsql as $$
begin
 begin execute p_sql; raise exception 'SEM_ERRO';
 exception when others then
  if sqlerrm='SEM_ERRO' then raise exception 'Esperava erro "%" em: %',p_msg,p_sql; end if;
  if position(p_msg in sqlerrm)=0 then raise exception 'Erro "%" diferente do esperado "%" em: %',sqlerrm,p_msg,p_sql; end if;
 end;
end $$;

-- Usuários: 1 geral, 2 admin, 3 secretaria (comum), 4 e 5 comuns vinculados, 6 comum sem atribuição
insert into auth.users(id) select ('c6000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,6) i;
insert into auth.sessions(id,user_id) select ('d6000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,('c6000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,6) i;
alter table ibo_next.accounts disable trigger ibo_sync_approved_tier;
insert into ibo_next.accounts(user_id,tier) select ('c6000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,case i when 1 then 'general' when 2 then 'admin' else 'common' end from generate_series(1,6) i
on conflict(user_id) do update set tier=excluded.tier;
alter table ibo_next.accounts enable trigger ibo_sync_approved_tier;
insert into ibo_next.assignments values('c6000000-0000-0000-0000-000000000003','secretaria');
insert into public.membros(id,nome,data_nascimento,telefone,situacao,excluido_em) values
 (9201,'Paulo Duplicado','1990-05-10',null,'Ativo',null),
 (9202,'paulo duplicado','1990-05-10','31999990000','Ativo',null),
 (9203,'Dois Vinculos','1980-01-01',null,'Ativo',null),
 (9204,'Dois Vinculos','1980-01-01',null,'Ativo',null),
 (9205,'Na Lixeira','1970-01-01',null,'Ativo',now());
insert into ibo_next.member_links(user_id,member_id,verified_at,verified_by) values
 ('c6000000-0000-0000-0000-000000000004',9203,now(),'c6000000-0000-0000-0000-000000000001'),
 ('c6000000-0000-0000-0000-000000000005',9204,now(),'c6000000-0000-0000-0000-000000000001');
insert into public.ministerios(nome,lider_id) values('Teste Merge',9202);

-- A) Privilégios
do $$ declare f text; begin
 foreach f in array array['public.ibo_member_merge_can()','public.ibo_member_merge_suggestions()','public.ibo_member_merge_search(text)','public.ibo_member_merge_preview(bigint,bigint)','public.ibo_member_merge(bigint,bigint,text)','public.ibo_member_merge_history()',
  'ibo_next.member_merge_can()','ibo_next.member_merge_suggestions()','ibo_next.member_merge_search(text)','ibo_next.member_merge_preview(bigint,bigint)','ibo_next.member_merge(bigint,bigint,text)','ibo_next.member_merge_history()'] loop
  if has_function_privilege('anon',f,'EXECUTE') then raise exception 'anon executa %',f; end if;
  if not has_function_privilege('authenticated',f,'EXECUTE') then raise exception 'authenticated sem execute em %',f; end if;
 end loop;
 if has_function_privilege('authenticated','ibo_next.member_merge_fill_columns()','EXECUTE') then raise exception 'auxiliar exposta'; end if;
 if has_table_privilege('authenticated','ibo_next.member_merges','SELECT') or has_table_privilege('anon','ibo_next.member_merges','SELECT') then raise exception 'histórico exposto'; end if;
end $$;

-- B) Quem pode
select public.t_as_user(6);
do $$ begin if public.ibo_member_merge_can() then raise exception 'comum sem atribuição pode'; end if; end $$;
select public.t_expect_err('select public.ibo_member_merge(9201,9202,''MESCLAR'')','Acesso negado');
select public.t_expect_err('select * from public.ibo_member_merge_search(''Paulo'')','Acesso negado');
select public.t_as_user(3);
do $$ begin if public.ibo_member_merge_can() then raise exception 'secretaria sem me/md pode'; end if; end $$;
reset role;
insert into ibo_next.profile_permissions values('secretaria','me'),('secretaria','md');
select public.t_as_user(3);
do $$ begin if not public.ibo_member_merge_can() then raise exception 'secretaria com me/md não pode'; end if; end $$;

-- C) Sugestões, busca e prévia
select public.t_as_user(2);
do $$ declare r jsonb; begin
 if not exists(select 1 from public.ibo_member_merge_suggestions() where id_a=9201 and id_b=9202) then raise exception 'sugestão ausente'; end if;
 if exists(select 1 from public.ibo_member_merge_suggestions() where id_a=9205 or id_b=9205) then raise exception 'lixeira sugerida'; end if;
 if (select count(*) from public.ibo_member_merge_search('duplic'))<>2 then raise exception 'busca'; end if;
 r:=public.ibo_member_merge_preview(9201,9202);
 if r->'fill' is distinct from '["telefone"]'::jsonb then raise exception 'fill %',r->'fill'; end if;
 if (r->'moved'->>'public.ministerios.lider_id')::int<>1 then raise exception 'moved %',r->'moved'; end if;
 if (public.ibo_member_merge_preview(9203,9204))->>'blocked' is null then raise exception 'sem bloqueio de duplo vínculo'; end if;
end $$;
select public.t_expect_err('select * from public.ibo_member_merge_search(''ab'')','Digite de 3');

-- D) Validações da mescla
select public.t_expect_err('select public.ibo_member_merge(9201,9202,''mesclar'')','Confirmação inválida');
select public.t_expect_err('select public.ibo_member_merge(9201,9201,''MESCLAR'')','dois cadastros diferentes');
select public.t_expect_err('select public.ibo_member_merge(9201,9205,''MESCLAR'')','indisponível');
select public.t_expect_err('select public.ibo_member_merge(9203,9204,''MESCLAR'')','conta vinculada');
reset role;
do $$ begin if (select count(*) from ibo_next.member_merges)<>0 then raise exception 'mescla bloqueada deixou histórico'; end if;
 if (select lider_id from public.ministerios where nome='Teste Merge')<>9202 then raise exception 'referência movida em mescla bloqueada'; end if; end $$;

-- E) Mescla correta (feita pela secretaria com permissões)
select public.t_as_user(3);
do $$ declare r jsonb; begin r:=public.ibo_member_merge(9201,9202,'MESCLAR'); if r->'filled' is distinct from '["telefone"]'::jsonb then raise exception 'filled %',r; end if; end $$;
reset role;
do $$ begin
 if (select telefone from public.membros where id=9201) is distinct from '31999990000' then raise exception 'telefone não completado'; end if;
 if (select excluido_em from public.membros where id=9202) is null then raise exception 'duplicado não excluído'; end if;
 if (select observacoes from public.membros where id=9202) not like '%Mesclado no cadastro #9201%' then raise exception 'observação'; end if;
 if (select excluido_em from public.membros where id=9201) is not null then raise exception 'principal excluído'; end if;
 if (select lider_id from public.ministerios where nome='Teste Merge')<>9201 then raise exception 'referência não movida'; end if;
 if (select count(*) from ibo_next.member_merges where principal_id=9201 and duplicate_id=9202 and duplicate_snapshot->>'nome'='paulo duplicado')<>1 then raise exception 'histórico'; end if;
 if (select count(*) from ibo_next.audit where action='member.merge' and subject='9202->9201')<>1 then raise exception 'auditoria'; end if;
end $$;
select public.t_as_user(1);
do $$ begin if (select count(*) from public.ibo_member_merge_history())<>1 then raise exception 'histórico visível'; end if; end $$;
select public.t_expect_err('select public.ibo_member_merge(9201,9202,''MESCLAR'')','indisponível');

-- F) Vínculo de conta do duplicado passa para o principal quando o principal não tem conta
reset role;
insert into ibo_next.member_links(user_id,member_id,verified_at,verified_by) values('c6000000-0000-0000-0000-000000000006',9201,now(),'c6000000-0000-0000-0000-000000000001');
insert into public.membros(id,nome,situacao) values(9206,'Sem Conta','Ativo');
select public.t_as_user(1);
select public.ibo_member_merge(9206,9201,'MESCLAR');
reset role;
do $$ begin if (select member_id from ibo_next.member_links where user_id='c6000000-0000-0000-0000-000000000006')<>9206 then raise exception 'vínculo não movido'; end if; end $$;
rollback;
