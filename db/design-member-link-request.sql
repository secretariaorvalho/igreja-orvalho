create table ibo_next.member_link_requests(user_id uuid primary key references auth.users(id) on delete cascade, full_name text not null check(length(btrim(full_name)) between 2 and 120), birth_date date not null, phone text not null check(length(phone) between 10 and 15), updated_at timestamptz not null default clock_timestamp());
alter table ibo_next.member_link_requests enable row level security;
revoke all on ibo_next.member_link_requests from public,anon,authenticated;
create function ibo_next.submit_member_link(p_name text,p_birth date,p_phone text) returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); phone_digits text:=regexp_replace(coalesce(p_phone,''),'[^0-9]','','g');
begin
 if u is null or not exists(select 1 from auth.sessions s where s.user_id=u and s.id::text=auth.jwt()->>'session_id') then raise exception 'Acesso negado'; end if;
 if not exists(select 1 from auth.users where id=u and email_confirmed_at is not null) then raise exception 'Confirme o e-mail'; end if;
 if p_name is null or length(btrim(p_name)) not between 2 and 120 or p_birth is null or p_birth>current_date or length(phone_digits) not between 10 and 15 then raise exception 'Dados inválidos'; end if;
 if exists(select 1 from ibo_next.accounts where user_id=u and blocked) then raise exception 'Acesso negado'; end if;
 insert into ibo_next.accounts(user_id,tier) values(u,'common') on conflict(user_id) do nothing;
 if exists(select 1 from ibo_next.member_links where user_id=u) then return true; end if;
 insert into ibo_next.member_link_requests(user_id,full_name,birth_date,phone) values(u,btrim(p_name),p_birth,phone_digits) on conflict(user_id) do update set full_name=excluded.full_name,birth_date=excluded.birth_date,phone=excluded.phone,updated_at=clock_timestamp();
 return true;
end $$;
create function ibo_next.member_link_status() returns text language sql stable security definer set search_path='' as $$ select case when ibo_next.actor_tier() is null then 'none' when exists(select 1 from ibo_next.member_links where user_id=auth.uid()) then 'linked' when exists(select 1 from ibo_next.member_link_requests where user_id=auth.uid()) then 'pending' else 'none' end $$;
create function public.ibo_submit_member_link(p_name text,p_birth date,p_phone text) returns boolean language sql security invoker set search_path='' as $$ select ibo_next.submit_member_link(p_name,p_birth,p_phone) $$;
create function public.ibo_member_link_status() returns text language sql stable security invoker set search_path='' as $$ select ibo_next.member_link_status() $$;
revoke all on function ibo_next.submit_member_link(text,date,text),ibo_next.member_link_status(),public.ibo_submit_member_link(text,date,text),public.ibo_member_link_status() from public,anon,authenticated;
grant execute on function ibo_next.submit_member_link(text,date,text),ibo_next.member_link_status(),public.ibo_submit_member_link(text,date,text),public.ibo_member_link_status() to authenticated;