-- Delivery reservations. No scheduler or network calls; dispatch disabled by default.
begin;
create table ibo_next.push_dispatch_control(singleton boolean primary key check(singleton), enabled boolean not null default false);
insert into ibo_next.push_dispatch_control(singleton) values(true);
create table ibo_next.push_deliveries(
 job_id bigint references ibo_next.push_jobs(id) on delete cascade,
 device_id bigint references ibo_next.push_devices(id) on delete cascade,
 status text not null default 'reserved' check(status in ('reserved','sent','failed','expired')),
 reserved_at timestamptz not null default now(),
 finished_at timestamptz,
 primary key(job_id,device_id)
);
alter table ibo_next.push_dispatch_control enable row level security;
alter table ibo_next.push_deliveries enable row level security;
revoke all on ibo_next.push_dispatch_control,ibo_next.push_deliveries from public,anon,authenticated;
create function ibo_next.reserve_push_batch(p_limit integer default 50) returns table(job_id bigint,device_id bigint,endpoint text,p256dh text,auth_secret text,kind text)
language plpgsql security definer set search_path='' as $fn$
begin
 if not exists(select 1 from ibo_next.push_dispatch_control where singleton and enabled) then return; end if;
 perform pg_advisory_xact_lock(78260143);
 return query with candidates as (
 select j.id as jid,d.id as did from ibo_next.push_jobs j join ibo_next.content_items c on c.id=j.event_id and c.revision=j.revision
 cross join ibo_next.push_devices d join ibo_next.accounts a on a.user_id=d.user_id
 where j.state='pending' and j.due_at<=now() and j.due_at>now()-interval '30 minutes'
 and c.state='published' and c.starts_at>now() and d.enabled and not a.blocked
 and ((c.audience='church' and exists(select 1 from ibo_next.member_links ml join public.membros m on m.id=ml.member_id where ml.user_id=a.user_id and m.situacao='Ativo' and m.excluido_em is null))
 or (c.audience='legend' and (exists(select 1 from ibo_next.legend_members l where l.user_id=a.user_id and l.active and l.group_id=c.group_id) or exists(select 1 from ibo_next.legend_managers g where g.user_id=a.user_id and g.group_id=c.group_id))))
 and not exists(select 1 from ibo_next.push_deliveries x where x.job_id=j.id and x.device_id=d.id)
 order by j.due_at,j.id,d.id limit greatest(1,least(coalesce(p_limit,50),100))
 ), reserved as (
 insert into ibo_next.push_deliveries(job_id,device_id) select jid,did from candidates on conflict do nothing returning push_deliveries.job_id,push_deliveries.device_id
 ) select r.job_id,r.device_id,d.endpoint,d.p256dh,d.auth_secret,case when j.kind='morning' then 'agenda' else 'reminder' end from reserved r join ibo_next.push_devices d on d.id=r.device_id join ibo_next.push_jobs j on j.id=r.job_id;
end $fn$;
create function ibo_next.finish_push_delivery(p_job bigint,p_device bigint,p_status text) returns boolean language plpgsql security definer set search_path='' as $fn$
begin
 if p_status not in ('sent','failed','expired') then raise exception 'Invalid outcome'; end if;
 update ibo_next.push_deliveries set status=p_status,finished_at=now() where job_id=p_job and device_id=p_device and status='reserved';
 if not found then return false; end if;
 if p_status='expired' then update ibo_next.push_devices set enabled=false where id=p_device; end if;
 return true;
end $fn$;
create function public.ibo_reserve_push_batch(p_limit integer default 50) returns table(job_id bigint,device_id bigint,endpoint text,p256dh text,auth_secret text,kind text) language sql security invoker set search_path='' as $fn$ select * from ibo_next.reserve_push_batch(p_limit) $fn$;
create function public.ibo_finish_push_delivery(p_job bigint,p_device bigint,p_status text) returns boolean language sql security invoker set search_path='' as $fn$ select ibo_next.finish_push_delivery(p_job,p_device,p_status) $fn$;
revoke all on function ibo_next.reserve_push_batch(integer),ibo_next.finish_push_delivery(bigint,bigint,text),public.ibo_reserve_push_batch(integer),public.ibo_finish_push_delivery(bigint,bigint,text) from public,anon,authenticated;
-- Worker grants intentionally deferred until isolated tests pass.
commit;
