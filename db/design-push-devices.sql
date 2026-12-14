-- Staging candidate. No grants to clients, no dispatch, no production migration.
begin;
create table ibo_next.push_devices (
 id bigint generated always as identity primary key,
 user_id uuid not null references ibo_next.accounts(user_id) on delete cascade,
 endpoint text not null unique check(length(endpoint) between 20 and 2048),
 p256dh text not null check(p256dh ~ '^[A-Za-z0-9_-]{87}$'),
 auth_secret text not null check(auth_secret ~ '^[A-Za-z0-9_-]{22}$'),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 enabled boolean not null default true
);
alter table ibo_next.push_devices enable row level security;
revoke all on ibo_next.push_devices from public,anon,authenticated;
revoke all on sequence ibo_next.push_devices_id_seq from public,anon,authenticated;
create function ibo_next.register_push_device(p_endpoint text,p_key text,p_auth text) returns boolean
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if ibo_next.actor_tier() is null or u is null then raise exception 'Acesso negado'; end if;
 -- Restrict to known browser push providers; sender must independently enforce
 -- exact HTTPS origin, no redirects, no private-address destinations.
 if p_endpoint is null or p_endpoint !~ '^https://(fcm[.]googleapis[.]com|updates[.]push[.]services[.]mozilla[.]com|web[.]push[.]apple[.]com)/[A-Za-z0-9_./~%+=?&:-]+$' then
   raise exception 'Provedor de notificações não permitido';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text, 421));
 if (select count(*) from ibo_next.push_devices where user_id=u and enabled)>=10
 and not exists(select 1 from ibo_next.push_devices where user_id=u and endpoint=p_endpoint and enabled) then raise exception 'Limite de dispositivos'; end if;
 insert into ibo_next.push_devices(user_id,endpoint,p256dh,auth_secret)
 values(u,p_endpoint,p_key,p_auth)
 on conflict(endpoint) do update set p256dh=excluded.p256dh,auth_secret=excluded.auth_secret,enabled=true,updated_at=now()
 where ibo_next.push_devices.user_id=u;
 return found;
end $$;
create function ibo_next.remove_push_device(p_endpoint text) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if ibo_next.actor_tier() is null then raise exception 'Acesso negado'; end if;
 delete from ibo_next.push_devices where user_id=auth.uid() and endpoint=p_endpoint;
 return found;
end $$;
revoke all on function ibo_next.register_push_device(text,text,text),ibo_next.remove_push_device(text) from public,anon,authenticated;
commit;
