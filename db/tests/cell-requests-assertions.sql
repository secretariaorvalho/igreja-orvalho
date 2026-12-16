-- CI only. Identidades e dados sintéticos; nunca executar em produção. Tudo é desfeito no rollback final.
-- Pré-requisito: db/design-cell-requests.sql aplicado e os stubs legados do passo de preparação do workflow.
\set ON_ERROR_STOP on
begin;
grant usage on schema ibo_next to authenticated;
grant execute on function ibo_next.actor_tier() to authenticated;
grant select on public.celulas,public.membros to authenticated;

create function public.t_as_user(n int) returns void language plpgsql as $$
begin
 reset role;
 perform set_config('request.jwt.claim.sub','c4000000-0000-0000-0000-'||lpad(n::text,12,'0'),true);
 perform set_config('request.jwt.claims',json_build_object('session_id','d4000000-0000-0000-0000-'||lpad(n::text,12,'0'))::text,true);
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

-- Usuários: 1 geral, 2 admin, 3 líder (célula 9001), 4 vice (9001), 5 líder (9002), 6 comum com vínculo, 7 comum sem vínculo
insert into auth.users(id) select ('c4000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,7) i;
insert into auth.sessions(id,user_id) select ('d4000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,('c4000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,7) i;
alter table ibo_next.accounts disable trigger ibo_sync_approved_tier;
insert into ibo_next.accounts(user_id,tier) select ('c4000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,case i when 1 then 'general' when 2 then 'admin' else 'common' end from generate_series(1,7) i
on conflict(user_id) do update set tier=excluded.tier;
alter table ibo_next.accounts enable trigger ibo_sync_approved_tier;
insert into public.membros(id,nome,situacao,excluido_em) values
 (9101,'Lia Líder','Ativo',null),(9102,'Vera Vice','Ativo',null),(9103,'Beto Líder','Ativo',null),(9104,'Caio Comum','Ativo',null),
 (9105,'Ana Anfitriã','Ativo',null),(9106,'Ex Membro','Ativo',now());
insert into ibo_next.member_links(user_id,member_id,verified_at,verified_by) values
 ('c4000000-0000-0000-0000-000000000003',9101,now(),'c4000000-0000-0000-0000-000000000001'),
 ('c4000000-0000-0000-0000-000000000004',9102,now(),'c4000000-0000-0000-0000-000000000001'),
 ('c4000000-0000-0000-0000-000000000005',9103,now(),'c4000000-0000-0000-0000-000000000001'),
 ('c4000000-0000-0000-0000-000000000006',9104,now(),'c4000000-0000-0000-0000-000000000001');
insert into public.celulas(id,nome,endereco,dia,horario,lider_id,vice_lider_id,anfitriao_id,atualizado_em) values
 (9001,'Alfa','Rua A, 1','Quarta-feira','19:30',9101,9102,9105,'2026-01-01 00:00:00+00'),
 (9002,'Beta',null,null,null,9103,null,null,'2026-01-01 00:00:00+00'),
 (9003,'Gama',null,null,null,null,null,null,'2026-01-01 00:00:00+00');
update public.membros set celula_id=9003 where id in (9105,9106);
insert into public.perfis(user_id,papel,celula_id) values('c4000000-0000-0000-0000-000000000007','secretaria',9003);

-- A) Privilégios e RLS
do $$ declare f text; begin
 foreach f in array array['public.ibo_submit_cell_request(bigint,jsonb)','public.ibo_decide_cell_request(bigint,text,text)','public.ibo_list_cell_requests()',
  'public.ibo_admin_save_cell(bigint,jsonb,timestamptz)','public.ibo_cell_delete_preview(bigint)','public.ibo_admin_delete_cell(bigint,timestamptz)',
  'public.minhas_celulas()','public.ibo_celulas_overview()','ibo_next.submit_cell_request(bigint,jsonb)','ibo_next.decide_cell_request(bigint,text,text)',
  'ibo_next.list_cell_requests()','ibo_next.admin_save_cell(bigint,jsonb,timestamptz)','ibo_next.cell_delete_preview(bigint)',
  'ibo_next.admin_delete_cell(bigint,timestamptz)','ibo_next.celulas_overview()'] loop
  if has_function_privilege('anon',f,'EXECUTE') then raise exception 'anon executa %',f; end if;
  if not has_function_privilege('authenticated',f,'EXECUTE') then raise exception 'authenticated sem execute em %',f; end if;
 end loop;
 foreach f in array array['ibo_next.cell_gate(boolean)','ibo_next.cell_leads(uuid,bigint)','ibo_next.cell_snapshot(public.celulas)','ibo_next.cell_clean(jsonb,text[],boolean)'] loop
  if has_function_privilege('anon',f,'EXECUTE') or has_function_privilege('authenticated',f,'EXECUTE') then raise exception 'auxiliar exposta: %',f; end if;
 end loop;
 if has_table_privilege('authenticated','public.celulas','INSERT') or has_table_privilege('authenticated','public.celulas','UPDATE') or has_table_privilege('authenticated','public.celulas','DELETE')
  or has_table_privilege('anon','public.celulas','INSERT') or has_table_privilege('anon','public.celulas','UPDATE') or has_table_privilege('anon','public.celulas','DELETE') then
  raise exception 'Escrita direta em celulas ainda liberada';
 end if;
 if has_table_privilege('authenticated','ibo_next.cell_edit_requests','INSERT') or has_table_privilege('authenticated','ibo_next.cell_edit_requests','UPDATE')
  or has_table_privilege('authenticated','ibo_next.cell_edit_requests','DELETE') or has_table_privilege('anon','ibo_next.cell_edit_requests','SELECT') then
  raise exception 'Privilégios indevidos em cell_edit_requests';
 end if;
 if has_table_privilege('authenticated','ibo_next.cell_deletions','SELECT') or has_table_privilege('anon','ibo_next.cell_deletions','SELECT') then raise exception 'cell_deletions exposta'; end if;
 if not (select relrowsecurity from pg_class where oid='ibo_next.cell_edit_requests'::regclass)
  or not (select relrowsecurity from pg_class where oid='ibo_next.cell_deletions'::regclass)
  or not (select relrowsecurity from pg_class where oid='public.celulas'::regclass) then raise exception 'RLS desligado'; end if;
 if exists(select 1 from pg_policies where schemaname='public' and tablename='celulas' and cmd in ('INSERT','UPDATE','DELETE')) then raise exception 'Política de escrita ainda existe'; end if;
end $$;

-- B) Escrita direta negada, mesmo para administrador geral
select public.t_as_user(1);
select public.t_expect_err($q$update public.celulas set nome='x' where id=9001$q$,'permission denied');
select public.t_expect_err($q$delete from public.celulas where id=9001$q$,'permission denied');
select public.t_expect_err($q$insert into public.celulas(id,nome) values(9999,'Direta')$q$,'permission denied');

-- C) Fluxo do líder e do vice
select public.t_as_user(3);
select set_config('t.r1',public.ibo_submit_cell_request(9001,'{"nome":"Alfa Nova","dia":"Sexta-feira","horario":"20:00","anfitriao_id":9105}')::text,false);
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"lider_id":9102}')$q$,'Campo não permitido');
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"vice_lider_id":null}')$q$,'Campo não permitido');
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"foo":1}')$q$,'Campo não permitido');
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"nome":"Alfa"}')$q$,'Nenhuma alteração');
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"endereco":"Rua Z"}')$q$,'pedido pendente');
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"dia":"Feriado"}')$q$,'Dia inválido');
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"anfitriao_id":9106}')$q$,'Membro inválido');
select public.t_expect_err($q$select public.ibo_submit_cell_request(9002,'{"nome":"Roubo"}')$q$,'Acesso negado');
select public.t_expect_err($q$select public.ibo_decide_cell_request(1,'approve',null)$q$,'Acesso negado');
select public.t_expect_err($q$select public.ibo_admin_save_cell(9001,'{"nome":"Direto"}','2026-01-01 00:00:00+00')$q$,'Acesso negado');
select public.t_expect_err($q$select public.ibo_admin_delete_cell(9001,'2026-01-01 00:00:00+00')$q$,'Acesso negado');
select public.t_expect_err($q$select public.ibo_cell_delete_preview(9001)$q$,'Acesso negado');
do $$ begin
 if (select count(*) from ibo_next.cell_edit_requests)<>1 then raise exception 'Líder deve ver só o próprio pedido'; end if;
 if jsonb_array_length(public.ibo_list_cell_requests())<>1 then raise exception 'Lista do líder'; end if;
 if (public.ibo_list_cell_requests()->0) ? 'solicitante' and (public.ibo_list_cell_requests()->0)->'solicitante' is distinct from 'null'::jsonb
  and (public.ibo_list_cell_requests()->0)->>'solicitante' is not null then raise exception 'Líder não deve ver nome do solicitante'; end if;
end $$;

select public.t_as_user(4);
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"endereco":"Rua do Vice"}')$q$,'pedido pendente');
select public.t_as_user(5);
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"endereco":"Outra"}')$q$,'Acesso negado');
do $$ begin
 if (select count(*) from ibo_next.cell_edit_requests)<>0 then raise exception 'Outro líder vê pedido alheio'; end if;
 if jsonb_array_length(public.ibo_list_cell_requests())<>0 then raise exception 'Lista de outro líder'; end if;
end $$;
select public.t_as_user(6);
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"endereco":"Comum"}')$q$,'Acesso negado');
select public.t_expect_err($q$select public.ibo_submit_cell_request(null,'{"nome":"Comum Nova"}')$q$,'Acesso negado');
select public.t_as_user(7);
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"endereco":"Sem vinculo"}')$q$,'Acesso negado');
select public.t_as_user(2);
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"endereco":"Admin"}')$q$,'Administradores alteram direto');

reset role;
do $$ declare r ibo_next.cell_edit_requests%rowtype; begin
 select * into r from ibo_next.cell_edit_requests where id=current_setting('t.r1')::bigint;
 if r.status<>'pendente' or r.kind<>'edit' or r.cell_id<>9001 or r.requester_member<>9101 then raise exception 'Pedido r1 incorreto'; end if;
 if r.proposed_data<>'{"nome":"Alfa Nova","dia":"Sexta-feira","horario":"20:00"}'::jsonb then raise exception 'Proposto r1: %',r.proposed_data; end if;
 if r.previous_data->>'nome'<>'Alfa' or r.previous_data->>'dia'<>'Quarta-feira' or r.previous_data->>'horario'<>'19:30' then raise exception 'Anterior r1: %',r.previous_data; end if;
 if r.base_updated_at<>'2026-01-01 00:00:00+00' then raise exception 'Base r1'; end if;
 if (select nome from public.celulas where id=9001)<>'Alfa' then raise exception 'Pedido alterou a célula antes da aprovação'; end if;
end $$;

-- D) Rejeição, aprovação e duplicidade
select public.t_as_user(2);
select public.t_expect_err(format($q$select public.ibo_decide_cell_request(%s,'reject',null)$q$,current_setting('t.r1')),'Motivo da rejeição');
select public.t_expect_err(format($q$select public.ibo_decide_cell_request(%s,'reject','  ')$q$,current_setting('t.r1')),'Motivo da rejeição');
select public.t_expect_err(format($q$select public.ibo_decide_cell_request(%s,'talvez','x')$q$,current_setting('t.r1')),'Decisão inválida');
select public.t_expect_err($q$select public.ibo_decide_cell_request(999999,'approve',null)$q$,'Pedido não encontrado');
select public.ibo_decide_cell_request(current_setting('t.r1')::bigint,'reject','Horário conflita com a reunião geral');
select public.t_expect_err(format($q$select public.ibo_decide_cell_request(%s,'approve',null)$q$,current_setting('t.r1')),'Pedido já decidido');
select public.t_as_user(3);
do $$ declare l jsonb:=public.ibo_list_cell_requests(); begin
 if l->0->>'status'<>'rejeitado' or l->0->>'motivo_rejeicao'<>'Horário conflita com a reunião geral' then raise exception 'Líder deve ver status e motivo: %',l; end if;
end $$;
select public.t_as_user(4);
select set_config('t.r2',public.ibo_submit_cell_request(9001,'{"endereco":"Rua Nova, 99"}')::text,false);
select public.t_as_user(2);
select public.ibo_decide_cell_request(current_setting('t.r2')::bigint,'approve',null);
select public.t_expect_err(format($q$select public.ibo_decide_cell_request(%s,'approve',null)$q$,current_setting('t.r2')),'Pedido já decidido');
select public.t_expect_err(format($q$select public.ibo_decide_cell_request(%s,'reject','Tarde demais')$q$,current_setting('t.r2')),'Pedido já decidido');
reset role;
do $$ begin
 if (select endereco from public.celulas where id=9001)<>'Rua Nova, 99' then raise exception 'Aprovação não aplicou'; end if;
 if (select nome from public.celulas where id=9001)<>'Alfa' then raise exception 'Aprovação alterou campo não pedido'; end if;
 if (select atualizado_em from public.celulas where id=9001)<=('2026-01-01 00:00:00+00')::timestamptz then raise exception 'atualizado_em não mudou'; end if;
 if (select decided_by from ibo_next.cell_edit_requests where id=current_setting('t.r2')::bigint)<>'c4000000-0000-0000-0000-000000000002' then raise exception 'Responsável não registrado'; end if;
end $$;

-- Concorrência por atualizado_em
select public.t_as_user(5);
select set_config('t.r3',public.ibo_submit_cell_request(9002,'{"nome":"Beta 2"}')::text,false);
select public.t_as_user(2);
select public.t_expect_err($q$select public.ibo_admin_save_cell(9002,'{"endereco":"Av. 1"}','2025-01-01 00:00:00+00')$q$,'alterada por outra pessoa');
select public.t_expect_err($q$select public.ibo_admin_save_cell(9002,'{"endereco":"Av. 1"}',null)$q$,'Informe a versão');
select public.ibo_admin_save_cell(9002,'{"endereco":"Av. 1"}','2026-01-01 00:00:00+00');
select public.t_expect_err(format($q$select public.ibo_decide_cell_request(%s,'approve',null)$q$,current_setting('t.r3')),'alterada depois do pedido');
select public.ibo_decide_cell_request(current_setting('t.r3')::bigint,'reject','Célula mudou, peça de novo');

-- Pedido de criação do líder
select public.t_as_user(3);
select set_config('t.r5',public.ibo_submit_cell_request(null,'{"nome":"Epsilon","dia":"Sábado","horario":"09:00"}')::text,false);
select public.t_expect_err($q$select public.ibo_submit_cell_request(null,'{"nome":"Outra"}')$q$,'pedido pendente');
select public.t_expect_err($q$select public.ibo_submit_cell_request(null,'{"nome":"Outra","lider_id":9101}')$q$,'Campo não permitido');
select public.t_expect_err($q$select public.ibo_submit_cell_request(null,'{"dia":"Sábado"}')$q$,'Nome inválido');
reset role;
do $$ begin
 if exists(select 1 from public.celulas where nome='Epsilon') then raise exception 'Pedido de criação criou a célula antes da aprovação'; end if;
end $$;
select public.t_as_user(2);
select public.ibo_decide_cell_request(current_setting('t.r5')::bigint,'approve',null);
reset role;
do $$ declare c public.celulas%rowtype; begin
 select * into c from public.celulas where nome='Epsilon';
 if c.id is null or c.lider_id<>9101 or c.dia<>'Sábado' or left(c.horario::text,5)<>'09:00' then raise exception 'Célula criada incorreta'; end if;
 if (select result_cell_id from ibo_next.cell_edit_requests where id=current_setting('t.r5')::bigint)<>c.id then raise exception 'result_cell_id'; end if;
 perform set_config('t.eps',c.id::text,false);
end $$;
select public.t_as_user(3);
select set_config('t.r6',public.ibo_submit_cell_request(null,'{"nome":"Zeta"}')::text,false);
select public.t_as_user(2);
select public.ibo_decide_cell_request(current_setting('t.r6')::bigint,'reject','Já existe célula na região');
reset role;
do $$ begin if exists(select 1 from public.celulas where nome='Zeta') then raise exception 'Rejeição criou célula'; end if; end $$;

-- E) Administração direta (geral e administrador)
select public.t_as_user(2);
select set_config('t.delta',(public.ibo_admin_save_cell(null,'{"nome":"Delta","dia":"Sexta-feira","horario":"20:00","anfitriao_id":9105}',null)->>'id'),false);
select public.t_expect_err($q$select public.ibo_admin_save_cell(null,'{"nome":"Xx","dia":"Feriado"}',null)$q$,'Dia inválido');
select public.t_expect_err($q$select public.ibo_admin_save_cell(null,'{"nome":"Xx","lider_id":9101,"vice_lider_id":9101}',null)$q$,'pessoas diferentes');
select public.t_expect_err($q$select public.ibo_admin_save_cell(null,'{"nome":"Xx","anfitriao_id":9106}',null)$q$,'Membro inválido');
select public.t_expect_err($q$select public.ibo_admin_save_cell(null,'{"nome":"Xx","foo":1}',null)$q$,'Campo não permitido');
select public.t_expect_err($q$select public.ibo_admin_save_cell(null,'{"nome":"Xx","horario":"25:00"}',null)$q$,'Horário inválido');
select public.t_expect_err($q$select public.ibo_admin_save_cell(9001,'{"vice_lider_id":9101}','2026-01-01 00:00:00+00')$q$,'alterada por outra pessoa');
select public.ibo_admin_save_cell(9003,'{"nome":"Gama 2","lider_id":9105}','2026-01-01 00:00:00+00');
select public.t_as_user(1);
select public.ibo_admin_save_cell(null,'{"nome":"Eta"}',null);
reset role;
do $$ begin
 if (select lider_id from public.celulas where id=9003)<>9105 or (select nome from public.celulas where id=9003)<>'Gama 2' then raise exception 'Edição administrativa'; end if;
 if (select anfitriao_id from public.celulas where nome='Delta')<>9105 then raise exception 'Criação administrativa'; end if;
end $$;

-- F) Leitura: políticas e visão geral
select set_config('ibo.test_perms','cv',true);
select set_config('ibo.test_leader','1',true);
select public.t_as_user(3);
do $$ declare o jsonb; begin
 if (select count(*) from public.celulas)<>2 then raise exception 'Líder deve ver só as próprias células (viu %)',(select count(*) from public.celulas); end if;
 if (select count(*) from public.minhas_celulas())<>2 then raise exception 'minhas_celulas'; end if;
 o:=public.ibo_celulas_overview();
 if jsonb_array_length(o)<>2 then raise exception 'Overview do líder: %',o; end if;
 if not exists(select 1 from jsonb_array_elements(o) e where (e->>'id')::bigint=9001 and (e->>'pode_solicitar')::boolean and e->'pedido'->>'status'='rejeitado') then raise exception 'Overview sem pode_solicitar/pedido: %',o; end if;
end $$;
select set_config('ibo.test_leader','0',true);
select public.t_as_user(6);
do $$ begin
 if jsonb_array_length(public.ibo_celulas_overview())<>6 then raise exception 'Leitor não líder com cv deve ver todas'; end if;
end $$;
select set_config('ibo.test_perms','',true);
select public.t_as_user(6);
do $$ begin if (select count(*) from public.celulas)<>0 then raise exception 'Sem permissão não deve ver células'; end if; end $$;
select public.t_expect_err($q$select public.ibo_celulas_overview()$q$,'sem permissao');
select public.t_as_user(2);
do $$ declare o jsonb; begin
 if (select count(*) from public.celulas)<>6 then raise exception 'Admin deve ver todas (viu %)',(select count(*) from public.celulas); end if;
 o:=public.ibo_celulas_overview();
 if jsonb_array_length(o)<>6 then raise exception 'Overview admin'; end if;
 if exists(select 1 from jsonb_array_elements(o) e where (e->>'pode_solicitar')::boolean) then raise exception 'Admin não solicita'; end if;
 if not exists(select 1 from jsonb_array_elements(o) e where e ? 'pedidos_pendentes') then raise exception 'Admin sem contagem de pedidos'; end if;
end $$;
select public.t_as_user(1);
do $$ begin if (select count(*) from public.celulas)<>6 then raise exception 'Geral deve ver todas'; end if; end $$;

-- G) Exclusão: prévia, versão, vínculos preservados e pedidos pendentes encerrados
select public.t_as_user(5);
select set_config('t.r7',public.ibo_submit_cell_request(9002,'{"nome":"Beta Final"}')::text,false);
select public.t_as_user(2);
do $$ declare p jsonb:=public.ibo_cell_delete_preview(9003); begin
 if (p->>'membros_ativos')::int<>1 or (p->>'membros_total')::int<>2 or (p->>'perfis')::int<>1 or (p->>'pedidos_pendentes')::int<>0 then raise exception 'Prévia 9003: %',p; end if;
 if public.ibo_cell_delete_preview(9002)->>'pedidos_pendentes'<>'1' then raise exception 'Prévia 9002'; end if;
 perform set_config('t.exp3',p->>'atualizado_em',false);
end $$;
select public.t_expect_err($q$select public.ibo_admin_delete_cell(9003,'2026-01-01 00:00:00+00')$q$,'alterada por outra pessoa');
select public.t_expect_err($q$select public.ibo_admin_delete_cell(9003,null)$q$,'Informe a versão');
select public.t_expect_err($q$select public.ibo_admin_delete_cell(8888,now())$q$,'não encontrada');
select public.ibo_admin_delete_cell(9003,current_setting('t.exp3')::timestamptz);
select set_config('t.exp2',public.ibo_cell_delete_preview(9002)->>'atualizado_em',false);
select public.ibo_admin_delete_cell(9002,current_setting('t.exp2')::timestamptz);
reset role;
do $$ declare d ibo_next.cell_deletions%rowtype; q ibo_next.cell_edit_requests%rowtype; begin
 if exists(select 1 from public.celulas where id in (9002,9003)) then raise exception 'Célula não foi excluída'; end if;
 select * into d from ibo_next.cell_deletions where cell_id=9003;
 if d.member_ids<>array[9105,9106]::bigint[] or d.profile_user_ids<>array['c4000000-0000-0000-0000-000000000007']::uuid[] or d.cell_data->>'nome'<>'Gama 2' then raise exception 'Cópia dos vínculos: %',d; end if;
 if exists(select 1 from public.membros where id in (9105,9106) and celula_id is not null) or exists(select 1 from public.perfis where celula_id=9003) then raise exception 'Vínculos não foram desfeitos'; end if;
 select * into q from ibo_next.cell_edit_requests where id=current_setting('t.r7')::bigint;
 if q.status<>'rejeitado' or q.rejection_reason<>'Célula excluída' or q.cell_id is not null or q.cell_name_snapshot<>'Beta' then raise exception 'Pedido pendente não foi encerrado: %',q; end if;
end $$;

-- H) Senha pendente e conta bloqueada
insert into ibo_next.password_flags(user_id,must_change) values('c4000000-0000-0000-0000-000000000003',true)
 on conflict(user_id) do update set must_change=true;
select public.t_as_user(3);
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"endereco":"Com senha pendente"}')$q$,'Acesso negado');
do $$ begin if (select count(*) from public.minhas_celulas())<>0 then raise exception 'Senha pendente deve zerar minhas_celulas'; end if; end $$;
reset role;
update ibo_next.password_flags set must_change=false where user_id='c4000000-0000-0000-0000-000000000003';
update ibo_next.accounts set blocked=true where user_id='c4000000-0000-0000-0000-000000000004';
select public.t_as_user(4);
select public.t_expect_err($q$select public.ibo_submit_cell_request(9001,'{"endereco":"Bloqueado"}')$q$,'Acesso negado');
do $$ begin if (select count(*) from public.minhas_celulas())<>0 then raise exception 'Conta bloqueada deve zerar minhas_celulas'; end if; end $$;
select public.t_as_user(3);
select public.ibo_submit_cell_request(9001,'{"endereco":"Depois da senha"}');

-- I) Auditoria completa
reset role;
do $$ begin
  if (select count(*) from ibo_next.audit where actor::text like 'c4000000%' and action='cell.request.submit')<>7 then raise exception 'audit submit'; end if;
  if (select count(*) from ibo_next.audit where actor::text like 'c4000000%' and action='cell.request.approve')<>2 then raise exception 'audit approve'; end if;
  if (select count(*) from ibo_next.audit where actor::text like 'c4000000%' and action='cell.request.reject')<>3 then raise exception 'audit reject'; end if;
  if (select count(*) from ibo_next.audit where actor::text like 'c4000000%' and action='cell.create')<>2 then raise exception 'audit create'; end if;
  if (select count(*) from ibo_next.audit where actor::text like 'c4000000%' and action='cell.update')<>2 then raise exception 'audit update'; end if;
  if (select count(*) from ibo_next.audit where actor::text like 'c4000000%' and action='cell.delete')<>2 then raise exception 'audit delete'; end if;
 if not exists(select 1 from ibo_next.audit where action='cell.update' and subject like 'cell:9003:prev=%') then raise exception 'audit sem dados anteriores'; end if;
end $$;
rollback;
