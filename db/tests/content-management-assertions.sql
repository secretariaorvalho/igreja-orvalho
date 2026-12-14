-- Isolated synthetic CI; no production records.
begin;
grant usage on schema ibo_next to authenticated;
grant execute on function public.ibo_list_content(text,text),public.ibo_register_event(bigint,boolean),ibo_next.list_content(text,text),ibo_next.register_event(bigint,boolean) to authenticated;
insert into auth.users(id) values('96000000-0000-0000-0000-000000000001'),('96000000-0000-0000-0000-000000000002'),('96000000-0000-0000-0000-000000000003');
insert into auth.sessions(id,user_id) select ('97000000-0000-0000-0000-00000000000'||i)::uuid,('96000000-0000-0000-0000-00000000000'||i)::uuid from generate_series(1,3) i;
insert into ibo_next.accounts(user_id,tier) values('96000000-0000-0000-0000-000000000001','admin'),('96000000-0000-0000-0000-000000000002','common'),('96000000-0000-0000-0000-000000000003','common');
insert into public.membros(id,nome,situacao) values(96001,'Participante A','Ativo'),(96002,'Participante B','Ativo');
insert into ibo_next.member_links values('96000000-0000-0000-0000-000000000002',96001,now(),'96000000-0000-0000-0000-000000000001'),('96000000-0000-0000-0000-000000000003',96002,now(),'96000000-0000-0000-0000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000001"}',true);
do $$ declare e bigint; begin
 e:=public.ibo_content_admin_save(null,null,'event','church',null,'Evento sintético','Descrição',now()+interval '1 day',now()+interval '2 days','Local',true,2);
 perform set_config('ibo.test_event',e::text,true);
 if not public.ibo_content_admin_state(e,0,'publish') then raise exception 'Publish failed'; end if;
 if not exists(select 1 from public.ibo_content_admin_list() where id=e and revision=1 and state='published') then raise exception 'Publication not persisted'; end if;
 if public.ibo_content_admin_save(e,1,'event','church',null,'Evento editado','Descrição',now()+interval '1 day',now()+interval '2 days','Local',true,2)<>e then raise exception 'Edit failed'; end if;
 begin perform public.ibo_content_admin_save(e,1,'event','church',null,'Versão antiga','',now()+interval '1 day',null,'Local',true,2); raise exception 'Stale update accepted'; exception when raise_exception then if sqlerrm<>'Conteúdo indisponível ou alterado' then raise; end if; end;
 perform public.ibo_content_admin_save(null,null,'announcement','church',null,'Comunicado teste','Texto',null,null,null,false,null);
 perform public.ibo_content_admin_save(null,null,'devotional','church',null,'Devocional teste','Texto',null,null,null,false,null);
end $$;
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000002',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000002"}',true);
do $$ declare e bigint:=current_setting('ibo.test_event')::bigint; begin
 if exists(select 1 from public.ibo_content_admin_list()) then raise exception 'Admin data leaked'; end if;
 if not exists(select 1 from public.ibo_list_content('church','event') where id=e and title='Evento editado') then raise exception 'Edited event not visible'; end if;
 if exists(select 1 from public.ibo_list_content('church','announcement')) then raise exception 'Draft exposed'; end if;
 if not public.ibo_register_event(e,false) then raise exception 'Registration failed'; end if;
 begin perform public.ibo_content_admin_state(e,2,'archive'); raise exception 'Unauthorized archive'; exception when raise_exception then if sqlerrm<>'Conteúdo indisponível ou alterado' then raise; end if; end;
end $$;
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000003',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000003"}',true);
do $$ begin if not public.ibo_register_event(current_setting('ibo.test_event')::bigint,false) then raise exception 'Second registration failed'; end if; end $$;
select set_config('request.jwt.claim.sub','96000000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claims','{"session_id":"97000000-0000-0000-0000-000000000001"}',true);
do $$ declare e bigint:=current_setting('ibo.test_event')::bigint; begin
 if not exists(select 1 from public.ibo_content_admin_list() where id=e and registered_count=2) then raise exception 'Registration count wrong'; end if;
 begin perform public.ibo_content_admin_save(e,2,'event','church',null,'Redução','',now()+interval '1 day',null,'Local',true,1); raise exception 'Capacity reduction accepted'; exception when raise_exception then if sqlerrm<>'Capacidade inferior às inscrições' then raise; end if; end;
 if not public.ibo_content_admin_state(e,2,'archive') then raise exception 'Archive failed'; end if;
 if not exists(select 1 from public.ibo_content_admin_list() where id=e and registered_count=0 and state='archived') then raise exception 'Archive not persisted'; end if;
end $$;
reset role;
do $$ begin if (select count(*) from ibo_next.event_registrations where event_id=current_setting('ibo.test_event')::bigint and cancelled_at is not null)<>2 then raise exception 'Cancellation history lost'; end if; end $$;
rollback;
