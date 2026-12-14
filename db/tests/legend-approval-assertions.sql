-- Isolated synthetic test. Never run against live records.
begin;
grant usage on schema ibo_next to authenticated;
grant execute on function ibo_next.my_served_tops(),ibo_next.my_legend(),public.ibo_my_legend() to authenticated;
insert into auth.users(id) values('92000000-0000-0000-0000-000000000001'),('92000000-0000-0000-0000-000000000002'),('92000000-0000-0000-0000-000000000003');
insert into auth.sessions(id,user_id) select ('93000000-0000-0000-0000-00000000000'||i)::uuid,('92000000-0000-0000-0000-00000000000'||i)::uuid from generate_series(1,3) i;
insert into ibo_next.accounts(user_id,tier) values('92000000-0000-0000-0000-000000000001','general'),('92000000-0000-0000-0000-000000000002','common'),('92000000-0000-0000-0000-000000000003','common');
-- Simulate a direct registration created by the leadership before the user creates an account.
insert into ibo_next.legend_groups(name) values('Grupo sintético 920');
select set_config('ibo.test.group_id',(select id::text from ibo_next.legend_groups where name='Grupo sintético 920'),true);
insert into ibo_next.legend_members(user_id,group_id,full_name,lgnd_number,top,top_date,top_end_date,track,city,country,birthday_visible,active,street,house_number)
values(null,(select min(id) from ibo_next.legend_groups),'Cadastro direto da liderança','SIM-920','TOP direto','2018-01-01','2019-02-01','Track original','BH','Brasil',true,true,'Rua preservada','123');
select set_config('ibo.test.direct_id',(select id::text from ibo_next.legend_members where lgnd_number='SIM-920' and user_id is null),true);
set local role authenticated;
select set_config('request.jwt.claim.sub','92000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"93000000-0000-0000-0000-000000000002"}',true);
do $$ begin
 if not public.ibo_save_legend_profile_request('{"full_name":"Legendário Sintético","lgnd_number":"SIM-920","top":"123","top_date":"2020-01-01","track":"Teste","city":"BH","country":"Brasil"}') then raise exception 'Registration failed'; end if;
 begin perform public.ibo_legend_pending(); raise exception 'Unauthorized list'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end;
 begin perform public.ibo_add_served_top_period('456','2021-01-01','2021-01-03','Teste','BH','MG','Brasil'); raise exception 'Unapproved registration'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end;
end $$;
select set_config('request.jwt.claim.sub','92000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"93000000-0000-0000-0000-000000000001"}',true);
do $$ declare g bigint; v timestamptz; l bigint; begin
 g:=current_setting('ibo.test.group_id')::bigint;
 select updated_at into v from public.ibo_legend_pending() where user_id='92000000-0000-0000-0000-000000000002';
 if v is null then raise exception 'Pending request missing'; end if;
 begin perform public.ibo_legend_approve('92000000-0000-0000-0000-000000000002',g,v-interval '1 second'); raise exception 'Stale approval'; exception when raise_exception then if sqlerrm<>'Cadastro alterado ou inexistente' then raise; end if; end;
 l:=public.ibo_legend_approve('92000000-0000-0000-0000-000000000002',null,v);
 if l is null or l<>current_setting('ibo.test.direct_id')::bigint or exists(select 1 from public.ibo_legend_pending() where user_id='92000000-0000-0000-0000-000000000002') then raise exception 'Approval did not link the original direct record'; end if;
end $$;
reset role;
do $$ begin
 if not exists(select 1 from ibo_next.legend_members where id=current_setting('ibo.test.direct_id')::bigint and user_id='92000000-0000-0000-0000-000000000002' and street='Rua preservada' and birthday_visible and top_end_date is null) then raise exception 'Direct record fields were not preserved'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','92000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"93000000-0000-0000-0000-000000000002"}',true);
do $$ declare t bigint; begin
 if not exists(select 1 from public.ibo_my_legend() where lgnd_number='SIM-920') then raise exception 'Active profile missing'; end if;
 t:=public.ibo_add_served_top_period('456','2021-01-01','2021-01-03','Teste','BH','MG','Brasil');
 if not exists(select 1 from public.ibo_my_served_top_periods() where id=t and top_end_date='2021-01-03') then raise exception 'TOP not persisted'; end if;
 begin perform public.ibo_add_served_top_period('789','2021-01-03','2021-01-01','Teste','BH','MG','Brasil'); raise exception 'Invalid period accepted'; exception when raise_exception then if sqlerrm<>'Período inválido' then raise; end if; end;
end $$;
select set_config('request.jwt.claim.sub','92000000-0000-0000-0000-000000000003',true);
select set_config('request.jwt.claims','{"session_id":"93000000-0000-0000-0000-000000000003"}',true);
do $$ begin
 if exists(select 1 from public.ibo_my_served_top_periods()) then raise exception 'Cross account TOP leak'; end if;
 if not public.ibo_save_legend_profile_request('{"full_name":"Outro Sintético","lgnd_number":"sim-920","top":"123","top_date":"2020-01-01","track":"Teste","city":"BH","country":"Brasil"}') then raise exception 'Second registration failed'; end if;
end $$;
select set_config('request.jwt.claim.sub','92000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"93000000-0000-0000-0000-000000000001"}',true);
do $$ declare g bigint; v timestamptz; begin
 select id into g from public.ibo_legend_groups_admin() where name='Grupo sintético 920';
 select updated_at into v from public.ibo_legend_pending() where user_id='92000000-0000-0000-0000-000000000003';
 begin perform public.ibo_legend_approve('92000000-0000-0000-0000-000000000003',g,v); raise exception 'Duplicate LGND accepted'; exception when raise_exception then if sqlerrm<>'LGND já vinculado' then raise; end if; end;
end $$;
reset role;
rollback;
