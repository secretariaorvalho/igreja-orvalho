begin;
do $test$ begin
if has_function_privilege('anon','public.ibo_add_served_top_roles(text,date,date,text,text,text,text,text[])','EXECUTE') then raise exception 'Anonymous write';end if;
begin perform ibo_next.add_served_top_roles('1','2020-01-01','2020-01-02','Teste','BH','MG','Brasil',array['Inválida']);raise exception 'Invalid role accepted';exception when raise_exception then if sqlerrm<>'Funções inválidas' then raise;end if;end;
begin perform ibo_next.add_served_top_roles('1','2020-01-01','2020-01-02','Teste','BH','MG','Brasil',array['Voz']);raise exception 'Unauthorized write';exception when raise_exception then if sqlerrm<>'Acesso negado' then raise;end if;end;
if exists(select 1 from ibo_next.my_served_top_roles()) then raise exception 'Unauthenticated read';end if;
end $test$;
rollback;

-- Dynamic catalog regression: added/renamed/deactivated roles must work for TOP history.
begin;
grant usage on schema ibo_next to authenticated;
insert into auth.users(id) values('96000000-0000-0000-0000-000000000001'),('96000000-0000-0000-0000-000000000002');
insert into auth.sessions(id,user_id) values('96100000-0000-0000-0000-000000000001','96000000-0000-0000-0000-000000000001'),('96100000-0000-0000-0000-000000000002','96000000-0000-0000-0000-000000000002');
insert into ibo_next.accounts(user_id,tier) values('96000000-0000-0000-0000-000000000001','general'),('96000000-0000-0000-0000-000000000002','common');
insert into ibo_next.legend_groups(name) values('Legendários IBO');
insert into ibo_next.legend_members(user_id,group_id,full_name,lgnd_number,top,top_date,top_end_date,track,city,country,active)
select '96000000-0000-0000-0000-000000000002',id,'Legendário com TOP','ROLE-960','TOP anterior','2025-01-01','2025-01-02','Track','BH','Brasil',true from ibo_next.legend_groups where name='Legendários IBO';
set local role authenticated;
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"96100000-0000-0000-0000-000000000001"}',true);
select set_config('ibo.test.role_id',public.ibo_legend_role_save(null,'Função Sintética',true)::text,true);
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"96100000-0000-0000-0000-000000000002"}',true);
select set_config('ibo.test.served_id',public.ibo_add_served_top_roles('TOP sintético','2026-12-01','2026-12-02','Track','BH','MG','Brasil',array['Função Sintética'])::text,true);
select public.ibo_edit_served_top(current_setting('ibo.test.served_id')::bigint,'TOP sintético editado','2026-12-01','2026-12-02','Track','BH','MG','Brasil',array['Função Sintética']);
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"96100000-0000-0000-0000-000000000001"}',true);
select set_config('ibo.test.new_role_id',public.ibo_legend_role_save(current_setting('ibo.test.role_id')::bigint,'Função Sintética Renomeada',true)::text,true);
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"96100000-0000-0000-0000-000000000002"}',true);
do $test$
begin
 if not exists(select 1 from public.ibo_my_served_top_roles() where id=current_setting('ibo.test.served_id')::bigint and served_roles=array['Função Sintética']) then raise exception 'Historical role label changed after rename'; end if;
 begin perform public.ibo_add_served_top_roles('TOP inválido','2026-12-03','2026-12-04','Track','BH','MG','Brasil',array['Função Sintética']); raise exception 'Inactive role accepted'; exception when raise_exception then if sqlerrm<>'Funções inválidas' then raise; end if; end;
end $test$;
select public.ibo_edit_served_top(current_setting('ibo.test.served_id')::bigint,'TOP sintético editado','2026-12-01','2026-12-02','Track','BH','MG','Brasil',array['Função Sintética Renomeada']);
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"96100000-0000-0000-0000-000000000001"}',true);
select public.ibo_legend_role_save(current_setting('ibo.test.new_role_id')::bigint,'Função Sintética Renomeada',false);
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"96100000-0000-0000-0000-000000000002"}',true);
do $test$
begin
 if not exists(select 1 from public.ibo_my_served_top_roles() where id=current_setting('ibo.test.served_id')::bigint and served_roles=array['Função Sintética Renomeada']) then raise exception 'Historical served role was not retained after deactivation'; end if;
 begin perform public.ibo_add_served_top_roles('TOP inativo','2026-12-03','2026-12-04','Track','BH','MG','Brasil',array['Função Sintética Renomeada']); raise exception 'Deactivated role accepted'; exception when raise_exception then if sqlerrm<>'Funções inválidas' then raise; end if; end;
end $test$;
reset role;
rollback;
