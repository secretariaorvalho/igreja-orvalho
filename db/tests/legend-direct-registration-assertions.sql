-- Synthetic regression test for direct Legendario registration. Never run against live records.
begin;
grant usage on schema ibo_next to authenticated;
insert into auth.users(id) values
 ('95000000-0000-0000-0000-000000000001'),
 ('95000000-0000-0000-0000-000000000002'),
 ('95000000-0000-0000-0000-000000000003');
insert into auth.sessions(id,user_id) values
 ('95100000-0000-0000-0000-000000000001','95000000-0000-0000-0000-000000000001'),
 ('95100000-0000-0000-0000-000000000002','95000000-0000-0000-0000-000000000002'),
 ('95100000-0000-0000-0000-000000000003','95000000-0000-0000-0000-000000000003');
insert into ibo_next.accounts(user_id,tier) values
 ('95000000-0000-0000-0000-000000000001','general'),
 ('95000000-0000-0000-0000-000000000002','common'),
 ('95000000-0000-0000-0000-000000000003','common');
insert into ibo_next.legend_groups(name) values('Legendários IBO');
insert into public.membros(id,nome,genero,estado_civil,situacao,ministerio,data_cadastro)
values(950001,'Líder Legendários Sintético','Masculino','Solteiro','Ativo','Legendários',current_date);
insert into public.ministerios(nome,lider_id) values('Legendários',950001);
insert into ibo_next.member_links(user_id,member_id,verified_at,verified_by)
values('95000000-0000-0000-0000-000000000002',950001,now(),'95000000-0000-0000-0000-000000000001');

set local role authenticated;
select set_config('request.jwt.claim.sub','95000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"95100000-0000-0000-0000-000000000001"}',true);
do $test$
begin
 if not public.ibo_legend_direct_access() then raise exception 'General administrator direct access denied'; end if;
end $test$;
select set_config('ibo.test.admin_direct_id',public.ibo_legend_direct_save(null,'{"full_name":"Cadastro direto Admin","lgnd_number":"DIRECT-950-1","top":"TOP 950","top_date":"2026-01-01","top_end_date":"2026-01-02","track":"Track","city":"BH","uf":"MG","country":"Brasil"}')::text,true);
do $test$
begin
 if not exists(select 1 from public.ibo_legend_direct_list() where id=current_setting('ibo.test.admin_direct_id')::bigint and full_name='Cadastro direto Admin' and not linked) then raise exception 'Admin direct registration missing'; end if;
end $test$;
select public.ibo_legend_direct_save(current_setting('ibo.test.admin_direct_id')::bigint,'{"full_name":"Cadastro direto editado","lgnd_number":"DIRECT-950-1","top":"TOP 950","top_date":"2026-01-01","top_end_date":"2026-01-02","track":"Track","city":"BH","uf":"MG","country":"Brasil"}');
do $test$
begin
 if not exists(select 1 from public.ibo_legend_direct_list() where id=current_setting('ibo.test.admin_direct_id')::bigint and full_name='Cadastro direto editado') then raise exception 'Direct registration edit failed'; end if;
 begin perform public.ibo_legend_direct_save(null,'{"full_name":"Duplicado","lgnd_number":"direct-950-1","top":"TOP 950","top_date":"2026-01-01","top_end_date":"2026-01-02","track":"Track","city":"BH","country":"Brasil"}'); raise exception 'Case-insensitive duplicate LGND accepted'; exception when raise_exception then if sqlerrm<>'LGND já cadastrado' then raise; end if; end;
end $test$;

select set_config('request.jwt.claim.sub','95000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"95100000-0000-0000-0000-000000000002"}',true);
do $test$
begin
 if not public.ibo_legend_direct_access() then raise exception 'Legendarios ministry leader direct access denied'; end if;
end $test$;
select set_config('ibo.test.leader_direct_id',public.ibo_legend_direct_save(null,'{"full_name":"Cadastro direto Líder","lgnd_number":"DIRECT-950-2","top":"TOP 951","top_date":"2026-01-01","top_end_date":"2026-01-02","track":"Track","city":"BH","uf":"MG","country":"Brasil"}')::text,true);
do $test$
begin
 if not exists(select 1 from public.ibo_legend_direct_list() where id=current_setting('ibo.test.leader_direct_id')::bigint and full_name='Cadastro direto Líder' and not linked) then raise exception 'Leader direct registration missing'; end if;
end $test$;

select set_config('request.jwt.claim.sub','95000000-0000-0000-0000-000000000003',true);
select set_config('request.jwt.claims','{"session_id":"95100000-0000-0000-0000-000000000003"}',true);
do $test$
begin
 if public.ibo_legend_direct_access() then raise exception 'Unassigned common user received direct access'; end if;
 begin perform public.ibo_legend_direct_save(null,'{"full_name":"Sem autorização","lgnd_number":"DIRECT-950-3","top":"TOP 952","top_date":"2026-01-01","top_end_date":"2026-01-02","track":"Track","city":"BH","country":"Brasil"}'); raise exception 'Unassigned common user created a direct registration'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end;
end $test$;
reset role;
do $test$
begin
 if (select count(*) from auth.users where id in ('95000000-0000-0000-0000-000000000001','95000000-0000-0000-0000-000000000002','95000000-0000-0000-0000-000000000003'))<>3 then raise exception 'Direct registration unexpectedly created credentials'; end if;
 if exists(select 1 from ibo_next.legend_members where lgnd_number='DIRECT-950-3') then raise exception 'Unauthorized direct row persisted'; end if;
end $test$;
rollback;
