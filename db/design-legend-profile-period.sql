begin;
alter table ibo_next.legend_members add column top_end_date date check(top_end_date>=top_date);
alter table ibo_next.legend_profile_requests add column top_end_date date check(top_end_date>=top_date);
create or replace function ibo_next.save_legend_profile_request(p jsonb) returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); d date; e date; b date;
begin
 if ibo_next.actor_tier() is null or u is null then raise exception 'Acesso negado'; end if;
 if p is null or jsonb_typeof(p)<>'object' then raise exception 'Dados inválidos'; end if;
 d:=(p->>'top_date')::date; e:=nullif(p->>'top_end_date','')::date; b:=nullif(p->>'birth_date','')::date;
 if e is not null and (e<d or e>current_date) then raise exception 'Período inválido'; end if;
 if d is null or d>current_date or b>current_date or b>d then raise exception 'Datas inválidas'; end if;
 insert into ibo_next.legend_profile_requests(user_id,full_name,lgnd_number,top,top_date,top_end_date,track,city,uf,country,birth_date)
 values(u,btrim(p->>'full_name'),btrim(p->>'lgnd_number'),btrim(p->>'top'),d,e,btrim(p->>'track'),btrim(p->>'city'),nullif(btrim(p->>'uf'),''),btrim(p->>'country'),b)
 on conflict(user_id) do update set full_name=excluded.full_name,lgnd_number=excluded.lgnd_number,top=excluded.top,top_date=excluded.top_date,top_end_date=excluded.top_end_date,track=excluded.track,city=excluded.city,uf=excluded.uf,country=excluded.country,birth_date=excluded.birth_date,updated_at=now();
 return true;
end $$;


create or replace function ibo_next.legend_approve(p_user uuid,p_group bigint,p_version timestamptz) returns bigint language plpgsql security definer set search_path='' as $$ declare r ibo_next.legend_profile_requests%rowtype; v bigint; begin
if coalesce(ibo_next.actor_tier(),'') not in ('general','admin') or (p_user=auth.uid() and ibo_next.actor_tier()<>'general') then raise exception 'Acesso negado'; end if;
if p_group is null then select coalesce((select group_id from ibo_next.legend_members where user_id=p_user),(select min(id) from ibo_next.legend_groups where lower(btrim(name))=lower('Legendários IBO'))) into p_group; end if;
select * into r from ibo_next.legend_profile_requests where user_id=p_user for update;
if not found or r.updated_at is distinct from p_version then raise exception 'Cadastro alterado ou inexistente'; end if;
if not exists(select 1 from ibo_next.accounts where user_id=p_user and not blocked) then raise exception 'Conta indisponível'; end if;
if not exists(select 1 from ibo_next.legend_groups where id=p_group) then raise exception 'Grupo inválido'; end if;
perform pg_advisory_xact_lock(829015);
if exists(select 1 from ibo_next.legend_members where lower(btrim(lgnd_number))=lower(btrim(r.lgnd_number)) and user_id is distinct from p_user) then raise exception 'LGND já vinculado'; end if;
if exists(select 1 from ibo_next.legend_members where user_id=p_user and group_id<>p_group) then raise exception 'Grupo divergente'; end if;
insert into ibo_next.legend_members(user_id,group_id,full_name,lgnd_number,top,top_date,top_end_date,track,city,uf,country,birth_date,active) values(p_user,p_group,r.full_name,r.lgnd_number,r.top,r.top_date,r.top_end_date,r.track,r.city,r.uf,r.country,r.birth_date,true) on conflict(user_id) do update set full_name=excluded.full_name,lgnd_number=excluded.lgnd_number,top=excluded.top,top_date=excluded.top_date,top_end_date=excluded.top_end_date,track=excluded.track,city=excluded.city,uf=excluded.uf,country=excluded.country,birth_date=excluded.birth_date,active=true returning id into v;
delete from ibo_next.legend_profile_requests where user_id=p_user;
insert into ibo_next.audit(actor,action,subject) values(auth.uid(),case when p_user=auth.uid() then 'legend.profile.self_approve' else 'legend.profile.approve' end,v::text); return v; end $$;



create function ibo_next.my_legend_period() returns table(legend_id bigint,full_name text,lgnd_number text,top text,top_date date,track text,city text,uf text,country text,top_end_date date,birth_date date) language sql stable security definer set search_path='' as $fn$ select l.id,l.full_name,l.lgnd_number,l.top,l.top_date,l.track,l.city,l.uf,l.country,l.top_end_date,l.birth_date from ibo_next.legend_members l where l.user_id=auth.uid() and l.active and ibo_next.actor_tier() is not null $fn$;
create function public.ibo_my_legend_period() returns table(legend_id bigint,full_name text,lgnd_number text,top text,top_date date,track text,city text,uf text,country text,top_end_date date,birth_date date) language sql stable security invoker set search_path='' as $fn$ select * from ibo_next.my_legend_period() $fn$;
revoke all on function ibo_next.my_legend_period(),public.ibo_my_legend_period() from public,anon,authenticated;
grant execute on function ibo_next.my_legend_period(),public.ibo_my_legend_period() to authenticated;
commit;