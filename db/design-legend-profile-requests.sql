create table ibo_next.legend_profile_requests (
 user_id uuid primary key references auth.users(id) on delete cascade,
 full_name text not null check(length(btrim(full_name)) between 2 and 120),
 lgnd_number text not null check(length(btrim(lgnd_number)) between 1 and 60),
 top text not null check(length(btrim(top)) between 1 and 120),
 top_date date not null, track text not null check(length(btrim(track)) between 1 and 120),
 city text not null check(length(btrim(city)) between 1 and 120), uf text check(length(uf)<=30),
 country text not null check(length(btrim(country)) between 1 and 120), birth_date date,
 updated_at timestamptz not null default now()
);
alter table ibo_next.legend_profile_requests enable row level security;
revoke all on ibo_next.legend_profile_requests from public,anon,authenticated;
create function ibo_next.save_legend_profile_request(p jsonb) returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); d date; b date;
begin
 if ibo_next.actor_tier() is null or u is null then raise exception 'Acesso negado'; end if;
 if p is null or jsonb_typeof(p)<>'object' then raise exception 'Dados inválidos'; end if;
 d:=(p->>'top_date')::date; b:=nullif(p->>'birth_date','')::date;
 if d is null or d>current_date or b>current_date or b>d then raise exception 'Datas inválidas'; end if;
 insert into ibo_next.legend_profile_requests(user_id,full_name,lgnd_number,top,top_date,track,city,uf,country,birth_date)
 values(u,btrim(p->>'full_name'),btrim(p->>'lgnd_number'),btrim(p->>'top'),d,btrim(p->>'track'),btrim(p->>'city'),nullif(btrim(p->>'uf'),''),btrim(p->>'country'),b)
 on conflict(user_id) do update set full_name=excluded.full_name,lgnd_number=excluded.lgnd_number,top=excluded.top,top_date=excluded.top_date,track=excluded.track,city=excluded.city,uf=excluded.uf,country=excluded.country,birth_date=excluded.birth_date,updated_at=now();
 return true;
end $$;
create function ibo_next.my_legend_profile_request() returns jsonb language sql stable security definer set search_path='' as $$
 select to_jsonb(r)-'user_id' from ibo_next.legend_profile_requests r where r.user_id=auth.uid() and ibo_next.actor_tier() is not null
$$;
create function public.ibo_save_legend_profile_request(p jsonb) returns boolean language sql security invoker set search_path='' as $$ select ibo_next.save_legend_profile_request(p) $$;
create function public.ibo_my_legend_profile_request() returns jsonb language sql stable security invoker set search_path='' as $$ select ibo_next.my_legend_profile_request() $$;
revoke all on function ibo_next.save_legend_profile_request(jsonb),ibo_next.my_legend_profile_request(),public.ibo_save_legend_profile_request(jsonb),public.ibo_my_legend_profile_request() from public,anon,authenticated;
grant execute on function ibo_next.save_legend_profile_request(jsonb),ibo_next.my_legend_profile_request(),public.ibo_save_legend_profile_request(jsonb),public.ibo_my_legend_profile_request() to authenticated;