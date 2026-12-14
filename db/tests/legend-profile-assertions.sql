-- Synthetic records only. Roll back every mutation.
begin;
grant usage on schema ibo_next to authenticated;
insert into auth.users(id) values('90000000-0000-0000-0000-000000000001'),('90000000-0000-0000-0000-000000000002');
insert into auth.sessions(id,user_id) values('91000000-0000-0000-0000-000000000001','90000000-0000-0000-0000-000000000001'),('91000000-0000-0000-0000-000000000002','90000000-0000-0000-0000-000000000002');
insert into ibo_next.accounts(user_id,tier) values('90000000-0000-0000-0000-000000000001','common'),('90000000-0000-0000-0000-000000000002','common');
do $$ begin
 if has_table_privilege('authenticated','ibo_next.legend_profile_requests','SELECT') or has_function_privilege('anon','public.ibo_save_legend_profile_request(jsonb)','EXECUTE') then raise exception 'Direct or anonymous access'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','90000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"91000000-0000-0000-0000-000000000001"}',true);
do $$ declare p jsonb:='{"full_name":"Pessoa Fictícia","lgnd_number":"TESTE-001","top":"123","top_date":"2020-01-01","track":"Teste","city":"BH","uf":"MG","country":"Brasil","birth_date":"1990-01-01","user_id":"90000000-0000-0000-0000-000000000002","tier":"general"}'; begin
 if not public.ibo_save_legend_profile_request(p) then raise exception 'Create failed'; end if;
 if public.ibo_my_legend_profile_request()->>'lgnd_number'<>'TESTE-001' then raise exception 'Read failed'; end if;
 if not public.ibo_save_legend_profile_request(p||'{"city":"Contagem"}') then raise exception 'Edit failed'; end if;
 if public.ibo_my_legend_profile_request()->>'city'<>'Contagem' then raise exception 'Edit not persisted'; end if;
 begin perform public.ibo_save_legend_profile_request(p||'{"top_date":"2999-01-01"}'); raise exception 'Invalid date accepted'; exception when raise_exception then if sqlerrm<>'Datas inválidas' then raise; end if; end;
end $$;
select set_config('request.jwt.claim.sub','90000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"91000000-0000-0000-0000-000000000002"}',true);
do $$ begin
 if public.ibo_my_legend_profile_request() is not null then raise exception 'Cross account leak'; end if;
end $$;
reset role;
do $$ begin
 if (select count(*) from ibo_next.legend_profile_requests where user_id='90000000-0000-0000-0000-000000000001')<>1 then raise exception 'Duplicate request'; end if;
 if exists(select 1 from ibo_next.legend_members where user_id='90000000-0000-0000-0000-000000000001') then raise exception 'Automatic membership'; end if;
 if (select tier from ibo_next.accounts where user_id='90000000-0000-0000-0000-000000000001')<>'common' then raise exception 'Privilege escalation'; end if;
end $$;
rollback;
