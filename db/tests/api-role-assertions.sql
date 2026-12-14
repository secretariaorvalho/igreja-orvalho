-- Synthetic role-level test. No grants survive this transaction.
begin;
insert into auth.users select ('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,3) i;
insert into auth.sessions select ('10000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,3) i;
insert into ibo_next.accounts(user_id,tier) select id,'common' from auth.users;
insert into public.membros(id,nome,situacao,genero) values(1,'Teste A','Ativo','Masculino'),(2,'Teste B','Ativo','Feminino');
insert into ibo_next.member_links values ('00000000-0000-0000-0000-000000000002',1,now(),'00000000-0000-0000-0000-000000000001'),('00000000-0000-0000-0000-000000000003',2,now(),'00000000-0000-0000-0000-000000000001');
-- Validate disabled baseline and test grants narrowly, never direct table access.
do $$ begin
 if has_function_privilege('anon','public.ibo_my_member()','EXECUTE') or has_function_privilege('authenticated','public.ibo_my_member()','EXECUTE') then raise exception 'unexpected activation'; end if;
end $$;
grant usage on schema ibo_next to authenticated;
grant execute on function ibo_next.my_member(),ibo_next.my_notifications(),ibo_next.actor_tier() to authenticated;
grant execute on function public.ibo_my_member(),public.ibo_my_notifications(),public.ibo_can_create_common_user() to authenticated;
set local role anon;
do $$ begin
 begin perform public.ibo_my_member(); raise exception 'anonymous accepted'; exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"10000000-0000-0000-0000-000000000002"}',true);
do $$ begin
 if (select count(*) from public.ibo_my_member())<>1 or (select member_id from public.ibo_my_member())<>1 then raise exception 'wrong member'; end if;
 if public.ibo_can_create_common_user() then raise exception 'common authorized'; end if;
 begin perform 1 from ibo_next.accounts; raise exception 'private table exposed'; exception when insufficient_privilege then null; end;
 begin perform public.ibo_decide_admin(1,true,'Teste'); raise exception 'admin endpoint enabled'; exception when insufficient_privilege then null; end;
end $$;
reset role;
delete from auth.sessions where user_id='00000000-0000-0000-0000-000000000002';
set local role authenticated;
do $$ begin
 if exists(select 1 from public.ibo_my_member()) then raise exception 'revoked session exposed'; end if;
end $$;
reset role;
rollback;
