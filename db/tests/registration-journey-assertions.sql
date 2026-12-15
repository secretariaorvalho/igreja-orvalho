-- Synthetic CI only; everything is rolled back. Run after design-registration-journey.sql.
begin;
grant usage on schema ibo_next to authenticated;
-- Concessões locais ao teste (desfeitas pelo rollback); em produção já existem.
grant execute on function public.ibo_my_member(),ibo_next.my_member(),public.ibo_member_link_status(),ibo_next.member_link_status(),public.ibo_submit_member_link(text,date,text),ibo_next.submit_member_link(text,date,text),public.ibo_save_legend_profile_request(jsonb),ibo_next.save_legend_profile_request(jsonb) to authenticated;
-- Usuários sintéticos: 1 novo, 2 sem conta (autocorreção), 3 membro, 4 legendário, 5 admin legado, 6 bloqueado, 7 admin novo, 8 secretaria legada
insert into auth.users(id,email_confirmed_at) select ('96000000-0000-0000-0000-00000000000'||i)::uuid,now() from generate_series(1,8) i;
insert into auth.sessions(id,user_id) select ('97000000-0000-0000-0000-00000000000'||i)::uuid,('96000000-0000-0000-0000-00000000000'||i)::uuid from generate_series(1,8) i;
alter table public.perfis disable trigger ibo_guard_legacy_admin;
insert into public.perfis(user_id) select ('96000000-0000-0000-0000-00000000000'||i)::uuid from generate_series(1,8) i;
update public.perfis set papel='admin' where user_id='96000000-0000-0000-0000-000000000005';
update public.perfis set papel='secretaria' where user_id='96000000-0000-0000-0000-000000000008';
alter table public.perfis enable trigger ibo_guard_legacy_admin;

do $$ begin
 -- Gatilho cria a conta comum para toda conta nova.
 if (select count(*) from ibo_next.accounts where user_id::text like '96000000-%')<>8 then raise exception 'Gatilho não criou as contas'; end if;
 if exists(select 1 from ibo_next.accounts where user_id::text like '96000000-%' and (tier<>'common' or blocked)) then raise exception 'Conta nova com privilégio'; end if;
 if exists(select 1 from ibo_next.assignments where user_id::text like '96000000-%') then raise exception 'Atribuição indevida'; end if;
end $$;
-- Prepara casos especiais como superusuário.
delete from ibo_next.accounts where user_id in('96000000-0000-0000-0000-000000000002','96000000-0000-0000-0000-000000000005','96000000-0000-0000-0000-000000000007');
insert into ibo_next.accounts(user_id,tier) values('96000000-0000-0000-0000-000000000007','admin');
update ibo_next.accounts set blocked=true where user_id='96000000-0000-0000-0000-000000000006';

do $$ begin
 if has_table_privilege('authenticated','ibo_next.registration_intents','SELECT,INSERT,UPDATE,DELETE') then raise exception 'Tabela exposta'; end if;
 if has_function_privilege('anon','public.ibo_registration_state()','EXECUTE') or has_function_privilege('anon','public.ibo_set_registration_journey(text)','EXECUTE') then raise exception 'anon com acesso'; end if;
 if not has_function_privilege('authenticated','public.ibo_registration_state()','EXECUTE') then raise exception 'authenticated sem acesso'; end if;
end $$;

set local role authenticated;

-- Usuário 1: conta nova, cadastro incompleto, sem solicitação criada.
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000001"}',true);
do $$ declare s jsonb; begin
 s:=public.ibo_registration_state();
 if s->>'state'<>'incomplete' or s->>'tier'<>'common' or s->'journey'<>'null'::jsonb or (s->>'member_pending')::boolean or (s->>'legend_pending')::boolean then raise exception 'Estado inicial incorreto: %',s; end if;
 if not public.ibo_set_registration_journey('legendario') then raise exception 'Jornada não salva'; end if;
 if public.ibo_registration_state()->>'journey'<>'legendario' then raise exception 'Jornada não retornada'; end if;
 if public.ibo_set_registration_journey('membro') is not true or public.ibo_registration_state()->>'journey'<>'membro' then raise exception 'Troca de jornada falhou'; end if;
 begin perform public.ibo_set_registration_journey('administrador_geral'); raise exception 'Jornada inválida aceita'; exception when raise_exception then if sqlerrm<>'Jornada inválida' then raise; end if; end;
 begin perform public.ibo_set_registration_journey(null); raise exception 'Jornada nula aceita'; exception when raise_exception then if sqlerrm<>'Jornada inválida' then raise; end if; end;
 -- A jornada não altera acesso.
 if public.ibo_registration_state()->>'state'<>'incomplete' or public.ibo_registration_state()->>'tier'<>'common' then raise exception 'Jornada alterou acesso'; end if;
 if public.ibo_member_link_status()<>'none' or exists(select 1 from public.ibo_my_member()) then raise exception 'Acesso indevido'; end if;
end $$;

-- Usuário 2: conta sem linha de acesso é refeita como comum, sem privilégio.
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000002"}',true);
do $$ begin
 if public.ibo_registration_state()->>'state'<>'incomplete' or public.ibo_registration_state()->>'tier'<>'common' then raise exception 'Autocorreção falhou'; end if;
end $$;

-- Usuário 3: somente o envio completo cria solicitação aguardando aprovação.
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000003',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000003"}',true);
do $$ declare s jsonb; begin
 if public.ibo_registration_state()->>'state'<>'incomplete' then raise exception 'Conta sem envio contada como pendente'; end if;
 begin perform public.ibo_submit_member_link('X',null,'1'); raise exception 'Dados inválidos aceitos'; exception when raise_exception then if sqlerrm<>'Dados inválidos' then raise; end if; end;
 if public.ibo_registration_state()->>'state'<>'incomplete' then raise exception 'Envio inválido criou solicitação'; end if;
 if not public.ibo_submit_member_link('Membro Sintético','1990-01-01','31999999999') then raise exception 'Envio falhou'; end if;
 s:=public.ibo_registration_state();
 if s->>'state'<>'pending' or not (s->>'member_pending')::boolean or (s->>'member_linked')::boolean or s->>'journey'<>'membro' then raise exception 'Estado após envio incorreto: %',s; end if;
 if exists(select 1 from public.ibo_my_member()) then raise exception 'Acesso antes da aprovação'; end if;
end $$;

-- Usuário 4: Legendário envia cadastro completo.
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000004',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000004"}',true);
do $$ declare s jsonb; begin
 if public.ibo_registration_state()->>'state'<>'incomplete' then raise exception 'Legendário incompleto contado'; end if;
 if not public.ibo_save_legend_profile_request(jsonb_build_object('full_name','Legendário Sintético','lgnd_number','LGND-96004','top','TOP 1','top_date','2024-01-01','top_end_date','2024-01-03','track','Track','city','Cidade','uf','MG','country','Brasil','birth_date','1990-01-01','marital_status','Solteiro','phone','31999999999','postal_code','30000-000','street','Rua','house_number','1','neighborhood','Centro','residential_city','Cidade','residential_uf','MG')) then raise exception 'Envio Legendário falhou'; end if;
 s:=public.ibo_registration_state();
 if s->>'state'<>'pending' or not (s->>'legend_pending')::boolean or s->>'journey'<>'legendario' or s->>'tier'<>'common' then raise exception 'Estado Legendário incorreto: %',s; end if;
end $$;

-- Usuário 5: administrador legado sem mapeamento nunca recebe conta comum automática.
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000005',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000005"}',true);
do $$ begin
 begin perform public.ibo_registration_state(); raise exception 'Admin legado sem mapeamento aceito'; exception when raise_exception then if sqlerrm<>'Conta administrativa sem mapeamento' then raise; end if; end;
 begin perform public.ibo_set_registration_journey('membro'); raise exception 'Jornada gravada para admin legado'; exception when raise_exception then if sqlerrm<>'Conta administrativa sem mapeamento' then raise; end if; end;
end $$;

-- Usuário 6: conta bloqueada permanece bloqueada.
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000006',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000006"}',true);
do $$ begin
 if public.ibo_registration_state()->>'state'<>'blocked' then raise exception 'Bloqueio ignorado'; end if;
 begin perform public.ibo_set_registration_journey('membro'); raise exception 'Bloqueado alterou jornada'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end;
end $$;

-- Usuário 7: administrador aprovado; usuário 8: secretaria legada.
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000007',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000007"}',true);
do $$ begin if public.ibo_registration_state()->>'state'<>'approved' or public.ibo_registration_state()->>'tier'<>'admin' then raise exception 'Administrador incorreto'; end if; end $$;
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000008',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000008"}',true);
do $$ begin if public.ibo_registration_state()->>'state'<>'approved' or public.ibo_registration_state()->>'tier'<>'common' or public.ibo_registration_state()->>'legacy_role'<>'secretaria' then raise exception 'Secretaria legada incorreta'; end if; end $$;

-- Sessão inválida, ausente ou de outra conta nunca lê estado alheio.
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000001"}',true);
do $$ begin begin perform public.ibo_registration_state(); raise exception 'Sessão de outra conta aceita'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end; end $$;
select set_config('request.jwt.claim.sub','',true);
select set_config('request.jwt.claims','{}',true);
do $$ begin begin perform public.ibo_registration_state(); raise exception 'Sem sessão aceito'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end; end $$;

reset role;
do $$ begin
 if exists(select 1 from ibo_next.accounts where user_id::text like '96000000-%' and tier<>'common' and user_id<>'96000000-0000-0000-0000-000000000007') then raise exception 'Privilégio alterado'; end if;
 if exists(select 1 from ibo_next.assignments where user_id::text like '96000000-%') then raise exception 'Atribuição criada pela jornada'; end if;
 if exists(select 1 from ibo_next.accounts where user_id='96000000-0000-0000-0000-000000000005') then raise exception 'Conta criada para admin legado'; end if;
 if not (select blocked from ibo_next.accounts where user_id='96000000-0000-0000-0000-000000000006') then raise exception 'Bloqueio removido'; end if;
end $$;
rollback;
