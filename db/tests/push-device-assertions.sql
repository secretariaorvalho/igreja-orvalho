begin;
grant usage on schema ibo_next to authenticated;
insert into auth.users(id) values('81000000-0000-0000-0000-000000000001'),('81000000-0000-0000-0000-000000000002');
insert into auth.sessions(id,user_id) values('82000000-0000-0000-0000-000000000001','81000000-0000-0000-0000-000000000001'),('82000000-0000-0000-0000-000000000002','81000000-0000-0000-0000-000000000002');
insert into ibo_next.accounts(user_id,tier) values('81000000-0000-0000-0000-000000000001','common'),('81000000-0000-0000-0000-000000000002','common');
do $test$ begin
if has_function_privilege('anon','public.ibo_register_push_device(text,text,text)','EXECUTE') or has_table_privilege('authenticated','ibo_next.push_devices','SELECT') then raise exception 'Push exposure'; end if;
end $test$;
set local role authenticated;
select set_config('request.jwt.claim.sub','81000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"82000000-0000-0000-0000-000000000001"}',true);
do $test$ begin
if not public.ibo_register_push_device('https://fcm.googleapis.com/fcm/send/synthetic',repeat('A',87),repeat('B',22)) then raise exception 'Register failed'; end if;
if not public.ibo_register_push_device('https://fcm.googleapis.com/fcm/send/synthetic',repeat('C',87),repeat('B',22)) then raise exception 'Refresh failed'; end if;
begin perform public.ibo_register_push_device('https://example.invalid/fake',repeat('A',87),repeat('B',22)); raise exception 'Invalid provider accepted'; exception when raise_exception then if sqlerrm<>'Provedor de notificações não permitido' then raise; end if; end;
end $test$;
select set_config('request.jwt.claim.sub','81000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"82000000-0000-0000-0000-000000000002"}',true);
do $test$ begin
if public.ibo_register_push_device('https://fcm.googleapis.com/fcm/send/synthetic',repeat('A',87),repeat('B',22)) then raise exception 'Cross account reassignment'; end if;
if public.ibo_remove_push_device('https://fcm.googleapis.com/fcm/send/synthetic') then raise exception 'Cross account deletion'; end if;
end $test$;
select set_config('request.jwt.claim.sub','81000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"82000000-0000-0000-0000-000000000001"}',true);
do $test$ begin
for i in 2..10 loop
if not public.ibo_register_push_device('https://fcm.googleapis.com/fcm/send/synthetic'||i,repeat('A',87),repeat('B',22)) then raise exception 'Register failed'; end if;
end loop;
begin perform public.ibo_register_push_device('https://fcm.googleapis.com/fcm/send/synthetic11',repeat('A',87),repeat('B',22)); raise exception 'Limit bypass'; exception when raise_exception then if sqlerrm<>'Limite de dispositivos' then raise; end if; end;
if not public.ibo_remove_push_device('https://fcm.googleapis.com/fcm/send/synthetic') then raise exception 'Own removal failed'; end if;
end $test$;
reset role;
rollback;