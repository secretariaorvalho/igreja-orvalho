-- Isolated test using synthetic accounts from activation-assertions.sql.
begin;
grant usage on schema ibo_next to authenticated;
grant execute on function ibo_next.direct_admin_decision(uuid,text,text),public.ibo_direct_admin_decision(uuid,text,text) to authenticated;
do $$ begin
 if has_function_privilege('anon','public.ibo_direct_admin_decision(uuid,text,text)','EXECUTE') then raise exception 'Anonymous access'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"10000000-0000-0000-0000-000000000002"}',true);
do $$ begin
 begin perform public.ibo_direct_admin_decision('00000000-0000-0000-0000-000000000003','appoint','Test'); raise exception 'Admin bypass'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"10000000-0000-0000-0000-000000000001"}',true);
do $$ begin
 begin perform public.ibo_direct_admin_decision('00000000-0000-0000-0000-000000000001','revoke','Test'); raise exception 'Self revoke'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end;
 begin perform public.ibo_direct_admin_decision('00000000-0000-0000-0000-000000000003','appoint',''); raise exception 'Missing reason'; exception when raise_exception then if sqlerrm<>'Justificativa obrigatória' then raise; end if; end;
 perform public.ibo_direct_admin_decision('00000000-0000-0000-0000-000000000003','appoint','Synthetic appointment');
end $$;
reset role;
do $$ begin
 if (select tier from ibo_next.accounts where user_id='00000000-0000-0000-0000-000000000003')<>'admin' or (select papel from public.perfis where user_id='00000000-0000-0000-0000-000000000003')<>'admin' then raise exception 'Appointment sync failed'; end if;
end $$;
set local role authenticated;
select public.ibo_direct_admin_decision('00000000-0000-0000-0000-000000000003','revoke','Synthetic revocation');
reset role;
do $$ begin
 if (select papel from public.perfis where user_id='00000000-0000-0000-0000-000000000003')<>'secretaria' then raise exception 'Restore failed'; end if;
 if (select count(*) from ibo_next.direct_admin_decisions)<>2 then raise exception 'Audit missing'; end if;
 if (select count(*) from ibo_next.notifications where event_key like 'admin-direct:%')<>2 then raise exception 'Notifications missing'; end if;
end $$;
rollback;
