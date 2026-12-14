-- Isolated test, rollback all records.
begin;
grant usage on schema ibo_next to authenticated;
grant execute on function public.ibo_member_birthdays(integer),public.ibo_legend_birthdays(integer),ibo_next.member_birthdays(integer),ibo_next.legend_birthdays(integer) to authenticated;
insert into auth.users(id) values('98000000-0000-0000-0000-000000000001'),('98000000-0000-0000-0000-000000000002'),('98000000-0000-0000-0000-000000000003');
insert into auth.sessions(id,user_id) select ('99000000-0000-0000-0000-00000000000'||i)::uuid,('98000000-0000-0000-0000-00000000000'||i)::uuid from generate_series(1,3) i;
insert into ibo_next.accounts(user_id,tier) values('98000000-0000-0000-0000-000000000001','general'),('98000000-0000-0000-0000-000000000002','common'),('98000000-0000-0000-0000-000000000003','common');
insert into public.membros(id,nome,data_nascimento,situacao,genero) values(98001,'Preferência A','1990-01-10','Ativo','Masculino'),(98002,'Preferência B','1990-01-11','Ativo','Masculino');
insert into ibo_next.member_links values('98000000-0000-0000-0000-000000000001',98001,now(),'98000000-0000-0000-0000-000000000001'),('98000000-0000-0000-0000-000000000002',98002,now(),'98000000-0000-0000-0000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','98000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"99000000-0000-0000-0000-000000000002"}',true);
do $$ begin
 if (public.ibo_my_preferences()->>'member_birthday')::boolean then raise exception 'Default consent enabled'; end if;
 if not public.ibo_set_preference('member_birthday',true) or not public.ibo_set_preference('prayer',true) then raise exception 'Preference save failed'; end if;
 if not (public.ibo_my_preferences()->>'prayer')::boolean then raise exception 'Prayer preference missing'; end if;
 if not exists(select 1 from public.ibo_member_birthdays(1) where full_name='Preferência B' and day=11) then raise exception 'Birthday not visible'; end if;
 if not public.ibo_set_preference('member_birthday',false) or not public.ibo_set_preference('prayer',false) then raise exception 'Withdrawal failed'; end if;
 if exists(select 1 from public.ibo_member_birthdays(1) where full_name='Preferência B') then raise exception 'Withdrawn birthday visible'; end if;
end $$;
select set_config('request.jwt.claim.sub','98000000-0000-0000-0000-000000000003',true);
select set_config('request.jwt.claims','{"session_id":"99000000-0000-0000-0000-000000000003"}',true);
do $$ begin
 begin perform public.ibo_set_preference('member_birthday',true); raise exception 'Unlinked consent accepted'; exception when raise_exception then if sqlerrm<>'Vínculo necessário' then raise; end if; end;
end $$;
reset role;
rollback;
