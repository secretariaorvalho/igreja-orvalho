begin;
insert into auth.users(id) values('81000000-0000-0000-0000-000000000001'),('81000000-0000-0000-0000-000000000002');
insert into auth.sessions(id,user_id) values('82000000-0000-0000-0000-000000000001','81000000-0000-0000-0000-000000000001'),('82000000-0000-0000-0000-000000000002','81000000-0000-0000-0000-000000000002');
insert into ibo_next.accounts(user_id,tier) values('81000000-0000-0000-0000-000000000001','admin'),('81000000-0000-0000-0000-000000000002','common');
select set_config('request.jwt.claim.sub','81000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"82000000-0000-0000-0000-000000000001"}',true);
do $test$ begin
perform public.salvar_permissoes('secretaria',array['mv']);
if not exists(select 1 from ibo_next.profile_permissions where profile_code='secretaria' and permission='mv') then raise exception 'Sync failed';end if;
begin perform public.salvar_permissoes('admin',array['mv']); raise exception 'Admin modified'; exception when raise_exception then if sqlerrm<>'Este acesso não pode ser configurado.' then raise; end if; end;
begin perform public.salvar_permissoes('general',array['mv']); raise exception 'General modified'; exception when raise_exception then if sqlerrm<>'Este acesso não pode ser configurado.' then raise; end if; end;
end $test$;
rollback;
