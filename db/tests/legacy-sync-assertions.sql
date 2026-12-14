begin;
insert into auth.users select ('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,4) i;
insert into auth.sessions select ('10000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid from generate_series(1,4) i;
-- Existing admin profiles simulate pre-cutover data; insert before enabling guard.
alter table public.perfis disable trigger ibo_guard_legacy_admin;
insert into public.perfis select id,case right(id::text,1) when '1' then 'admin' when '2' then 'admin' else 'secretaria' end from auth.users;
alter table public.perfis enable trigger ibo_guard_legacy_admin;
insert into ibo_next.accounts(user_id,tier) select id,case right(id::text,1) when '1' then 'general' when '2' then 'admin' else 'common' end from auth.users;
do $$ declare r bigint; target uuid:='00000000-0000-0000-0000-000000000003'; begin
 begin update public.perfis set papel='admin' where user_id=target; raise exception 'direct promotion accepted'; exception when raise_exception then if sqlerrm<>'Alteração privilegiada exige aprovação pelo novo fluxo' then raise; end if; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
 perform set_config('request.jwt.claims','{"session_id":"10000000-0000-0000-0000-000000000002"}',true);
 r:=ibo_next.request_admin(target,'appoint','Teste');
 perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
 perform set_config('request.jwt.claims','{"session_id":"10000000-0000-0000-0000-000000000001"}',true);
 perform ibo_next.decide_admin(r,true,'Teste');
 if (select papel from public.perfis where user_id=target)<>'admin' then raise exception 'legacy promotion failed'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
 perform set_config('request.jwt.claims','{"session_id":"10000000-0000-0000-0000-000000000002"}',true);
 r:=ibo_next.request_admin(target,'revoke','Teste');
 perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
 perform set_config('request.jwt.claims','{"session_id":"10000000-0000-0000-0000-000000000001"}',true);
 perform ibo_next.decide_admin(r,true,'Teste');
 if (select papel from public.perfis where user_id=target)<>'secretaria' then raise exception 'legacy role restoration failed'; end if;
 if exists(select 1 from ibo_next.legacy_change_ticket) then raise exception 'ticket not consumed'; end if;
 begin update ibo_next.accounts set tier='common' where user_id=auth.uid(); raise exception 'general revoked'; exception when raise_exception then if sqlerrm<>'Administrador Geral exige procedimento separado' then raise; end if; end;
end $$;
rollback;
