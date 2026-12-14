begin;
insert into auth.users(id) values('83000000-0000-0000-0000-000000000001');
insert into ibo_next.accounts(user_id,tier) values('83000000-0000-0000-0000-000000000001','general');
do $test$ declare e bigint; d timestamptz:=(((now() at time zone 'America/Sao_Paulo')::date+2)+time '20:00') at time zone 'America/Sao_Paulo'; begin
insert into ibo_next.content_items(kind,audience,title,body,starts_at,state,created_by) values('event','church','Simulação','',d,'draft','83000000-0000-0000-0000-000000000001') returning id into e;
if exists(select 1 from ibo_next.push_jobs where event_id=e) then raise exception 'Draft scheduled'; end if;
update ibo_next.content_items set state='published',revision=1 where id=e;
if (select count(*) from ibo_next.push_jobs where event_id=e and state='pending')<>2 then raise exception 'Default reminders incorrect'; end if;
update ibo_next.content_items set starts_at=d+interval '1 day',revision=2,push_five_hours=true where id=e;
if (select count(*) from ibo_next.push_jobs where event_id=e and revision=2 and state='pending')<>3 or exists(select 1 from ibo_next.push_jobs where event_id=e and revision=1 and state='pending') then raise exception 'Reschedule incorrect'; end if;
update ibo_next.content_items set state='archived',revision=3 where id=e;
if exists(select 1 from ibo_next.push_jobs where event_id=e and state='pending') then raise exception 'Archive failed'; end if;
if has_table_privilege('authenticated','ibo_next.push_jobs','SELECT') or has_table_privilege('anon','ibo_next.push_jobs','SELECT') then raise exception 'Queue exposed'; end if;
end $test$;
rollback;
