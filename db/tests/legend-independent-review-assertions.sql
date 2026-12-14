begin;
insert into auth.users(id) values('87000000-0000-0000-0000-000000000001'),('87000000-0000-0000-0000-000000000002');
insert into auth.sessions(id,user_id) values('88000000-0000-0000-0000-000000000001','87000000-0000-0000-0000-000000000001'),('88000000-0000-0000-0000-000000000002','87000000-0000-0000-0000-000000000002');
insert into ibo_next.accounts(user_id,tier) values('87000000-0000-0000-0000-000000000001','general'),('87000000-0000-0000-0000-000000000002','admin');
grant usage on schema ibo_next to authenticated;
set local role authenticated;
select set_config('request.jwt.claim.sub','87000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"88000000-0000-0000-0000-000000000001"}',true);
do $test$ declare v timestamptz; begin
perform public.ibo_save_legend_profile_request('{"full_name":"Administrador sintético","lgnd_number":"SIM-870","top":"123","top_date":"2020-01-01","track":"Teste","city":"BH","country":"Brasil"}');
select updated_at into v from public.ibo_legend_pending() where user_id=auth.uid();
begin perform public.ibo_legend_approve(auth.uid(),null,v);raise exception 'Self approval';exception when raise_exception then if sqlerrm<>'Acesso negado' then raise;end if;end;
end $test$;
select set_config('request.jwt.claim.sub','87000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"88000000-0000-0000-0000-000000000002"}',true);
do $test$ declare v timestamptz; begin
select updated_at into v from public.ibo_legend_pending() where user_id='87000000-0000-0000-0000-000000000001';
if public.ibo_legend_approve('87000000-0000-0000-0000-000000000001',null,v) is null then raise exception 'Independent approval failed';end if;
end $test$;
reset role;
do $test$ begin if not exists(select 1 from ibo_next.legend_members l join ibo_next.legend_groups g on g.id=l.group_id where l.user_id='87000000-0000-0000-0000-000000000001' and g.name='Legendários IBO' and l.active) then raise exception 'Default group missing';end if;end $test$;
rollback;
