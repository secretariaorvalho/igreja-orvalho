begin;
insert into auth.users(id) values('85000000-0000-0000-0000-000000000001'),('85000000-0000-0000-0000-000000000002');
insert into auth.sessions(id,user_id) values('86000000-0000-0000-0000-000000000001','85000000-0000-0000-0000-000000000001'),('86000000-0000-0000-0000-000000000002','85000000-0000-0000-0000-000000000002');
insert into ibo_next.accounts(user_id,tier) values('85000000-0000-0000-0000-000000000001','general'),('85000000-0000-0000-0000-000000000002','common');
insert into public.membros(id,nome,data_nascimento,situacao,genero) values(85001,'Sintético A','1990-01-01','Ativo','Masculino'),(85002,'Sintético B','1990-01-01','Ativo','Masculino'),(85003,'Sintético C','1990-01-01','Ativo','Feminino');
insert into ibo_next.prayer_participants(member_id,opted_in) values(85001,true),(85002,true),(85003,true);
grant usage on schema ibo_next to authenticated;
set local role authenticated;
select set_config('request.jwt.claim.sub','85000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"86000000-0000-0000-0000-000000000001"}',true);
do $test$ declare v bigint; begin
if jsonb_array_length(public.ibo_prayer_management_snapshot()->'people')<>3 then raise exception 'Snapshot incorrect'; end if;
begin perform public.ibo_save_prayer_draft(null,'[]'); raise exception 'Incomplete accepted'; exception when raise_exception then if sqlerrm<>'Distribuição incompleta' then raise; end if; end;
v:=public.ibo_save_prayer_draft(null,'[{"from":"85001","to":"85002"},{"from":"85002","to":"85001"}]');
if (public.ibo_prayer_management_snapshot()->>'published_version') is not null then raise exception 'Auto publish'; end if;
if not public.ibo_confirm_prayer_draft(v,null) then raise exception 'Publish failed'; end if;
if (public.ibo_prayer_management_snapshot()->>'published_version')::bigint<>v then raise exception 'Publish missing'; end if;
end $test$;
select set_config('request.jwt.claim.sub','85000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"86000000-0000-0000-0000-000000000002"}',true);
do $test$ begin
begin perform public.ibo_prayer_management_snapshot(); raise exception 'Unauthorized accepted'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end;
end $test$;
reset role;
rollback;
