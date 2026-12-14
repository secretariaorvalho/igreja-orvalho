-- Disabled dispatch: this queue contains only event IDs, no personal information.
begin;
create table ibo_next.push_jobs (
 id bigint generated always as identity primary key,
 event_id bigint not null references ibo_next.content_items(id) on delete cascade,
 revision bigint not null,
 kind text not null check(kind in ('morning','two_hours','five_hours')),
 due_at timestamptz not null,
 state text not null default 'pending' check(state in ('pending','cancelled','completed')),
 unique(event_id,revision,kind)
);
alter table ibo_next.push_jobs enable row level security;
revoke all on ibo_next.push_jobs from public,anon,authenticated;
revoke all on sequence ibo_next.push_jobs_id_seq from public,anon,authenticated;
alter table ibo_next.content_items add column push_five_hours boolean not null default false;
create function ibo_next.sync_push_jobs() returns trigger language plpgsql security definer set search_path='' as $fn$
declare am timestamptz; slot timestamptz; five timestamptz; d date; k text; hours int;
begin
 if tg_op='UPDATE' then
 if new.revision=old.revision and new.state=old.state and new.starts_at is not distinct from old.starts_at and new.push_five_hours=old.push_five_hours then return new; end if;
 end if;
 update ibo_next.push_jobs set state='cancelled' where event_id=new.id and state='pending';
 if new.kind<>'event' or new.state<>'published' or new.starts_at<=now() then return new; end if;
 d:=(new.starts_at at time zone 'America/Sao_Paulo')::date;
 am:=(d+time '09:00') at time zone 'America/Sao_Paulo';
 if am>now() and am<new.starts_at then
 insert into ibo_next.push_jobs(event_id,revision,kind,due_at) values(new.id,new.revision,'morning',am) on conflict(event_id,revision,kind) do update set due_at=excluded.due_at,state='pending' where ibo_next.push_jobs.state='cancelled';
 end if;
 foreach hours in array array[5,2] loop
 if hours=5 and not new.push_five_hours then continue; end if;
 k:=case when hours=5 then 'five_hours' else 'two_hours' end;
 slot:=new.starts_at-make_interval(hours=>hours);
 if slot<=now() or (slot at time zone 'America/Sao_Paulo')::date<>d or (slot at time zone 'America/Sao_Paulo')::time<time '07:00' then continue; end if;
 if exists(select 1 from ibo_next.push_jobs j where j.event_id=new.id and j.revision=new.revision and j.state='pending' and abs(extract(epoch from j.due_at-slot))<3600) then continue; end if;
 insert into ibo_next.push_jobs(event_id,revision,kind,due_at) values(new.id,new.revision,k,slot) on conflict(event_id,revision,kind) do update set due_at=excluded.due_at,state='pending' where ibo_next.push_jobs.state='cancelled';
 end loop;
 return new;
end $fn$;
revoke all on function ibo_next.sync_push_jobs() from public,anon,authenticated;
create trigger ibo_sync_push_jobs after insert or update of revision,state,starts_at,push_five_hours on ibo_next.content_items for each row execute function ibo_next.sync_push_jobs();
commit;
