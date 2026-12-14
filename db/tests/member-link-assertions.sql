-- Synthetic CI only; rollback all test records.
begin;
grant usage on schema ibo_next to authenticated;
grant execute on function public.ibo_my_member(),ibo_next.my_member() to authenticated;
insert into auth.users(id,email_confirmed_at) values('94000000-0000-0000-0000-000000000001',now()),('94000000-0000-0000-0000-000000000002',now()),('94000000-0000-0000-0000-000000000003',null),('94000000-0000-0000-0000-000000000004',now());
insert into auth.sessions(id,user_id) select ('95000000-0000-0000-0000-00000000000'||i)::uuid,('94000000-0000-0000-0000-00000000000'||i)::uuid from generate_series(1,4) i;
insert into ibo_next.accounts(user_id,tier) values('94000000-0000-0000-0000-000000000001','common');
insert into ibo_next.assignments values('94000000-0000-0000-0000-000000000001','secretaria');
insert into ibo_next.profile_permissions values('secretaria','ma'),('secretaria','mv') on conflict do nothing;
insert into public.membros(id,nome,data_nascimento,telefone,situacao) values(94001,'Membro Sintético','1990-01-01','31999999999','Ativo'),(94002,'Membro Sintético','1990-01-01','31999999999','Inativo');
do $$ begin if has_table_privilege('authenticated','ibo_next.member_link_requests','SELECT') or has_function_privilege('anon','public.ibo_submit_member_link(text,date,text)','EXECUTE') then raise exception 'Data exposed'; end if; end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','94000000-0000-0000-0000-000000000003',true);
select set_config('request.jwt.claims','{"session_id":"95000000-0000-0000-0000-000000000003"}',true);
do $$ begin
 begin perform public.ibo_submit_member_link('Membro Sintético','1990-01-01','31999999999'); raise exception 'Unconfirmed email accepted'; exception when raise_exception then if sqlerrm<>'Confirme o e-mail' then raise; end if; end;
end $$;
select set_config('request.jwt.claim.sub','94000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"95000000-0000-0000-0000-000000000002"}',true);
do $$ begin
 if not public.ibo_submit_member_link('Membro Sintético','1990-01-01','31999999999') then raise exception 'Submit failed'; end if;
 if public.ibo_member_link_status()<>'pending' or exists(select 1 from public.ibo_my_member()) then raise exception 'Premature access'; end if;
 begin perform public.ibo_pending_member_links(); raise exception 'Unauthorized list'; exception when raise_exception then if sqlerrm<>'Acesso negado' then raise; end if; end;
end $$;
select set_config('request.jwt.claim.sub','94000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"95000000-0000-0000-0000-000000000001"}',true);
do $$ declare v timestamptz; begin
 if not public.ibo_can_review_member_links() then raise exception 'Secretary not authorized'; end if;
 select updated_at into v from public.ibo_pending_member_links() where user_id='94000000-0000-0000-0000-000000000002';
 if v is null or (select count(*) from public.ibo_member_link_candidates('94000000-0000-0000-0000-000000000002'))<>1 then raise exception 'Candidate lookup failed'; end if;
 begin perform public.ibo_approve_member_link('94000000-0000-0000-0000-000000000002',94002,v); raise exception 'Inactive member approved'; exception when raise_exception then if sqlerrm<>'Cadastro divergente' then raise; end if; end;
 begin perform public.ibo_approve_member_link('94000000-0000-0000-0000-000000000002',94001,v-interval '1 second'); raise exception 'Stale approval'; exception when raise_exception then if sqlerrm<>'Solicitação alterada' then raise; end if; end;
 if not public.ibo_approve_member_link('94000000-0000-0000-0000-000000000002',94001,v) then raise exception 'Approval failed'; end if;
end $$;
select set_config('request.jwt.claim.sub','94000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"95000000-0000-0000-0000-000000000002"}',true);
do $$ begin if public.ibo_member_link_status()<>'linked' or not exists(select 1 from public.ibo_my_member() where member_id=94001) then raise exception 'Link not available'; end if; end $$;
select set_config('request.jwt.claim.sub','94000000-0000-0000-0000-000000000004',true);
select set_config('request.jwt.claims','{"session_id":"95000000-0000-0000-0000-000000000004"}',true);
do $$ begin if not public.ibo_submit_member_link('Membro Sintético','1990-01-01','31999999999') or exists(select 1 from public.ibo_my_member()) then raise exception 'Cross account access'; end if; end $$;
select set_config('request.jwt.claim.sub','94000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"95000000-0000-0000-0000-000000000001"}',true);
do $$ declare v timestamptz; begin
 select updated_at into v from public.ibo_pending_member_links() where user_id='94000000-0000-0000-0000-000000000004';
 if exists(select 1 from public.ibo_member_link_candidates('94000000-0000-0000-0000-000000000004')) then raise exception 'Linked candidate exposed'; end if;
 begin perform public.ibo_approve_member_link('94000000-0000-0000-0000-000000000004',94001,v); raise exception 'Duplicate link accepted'; exception when unique_violation then null; end;
end $$;
reset role;
rollback;
