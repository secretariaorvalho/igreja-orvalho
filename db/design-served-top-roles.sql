begin;
alter table ibo_next.served_tops add column if not exists served_roles text[] not null default '{}';
alter table ibo_next.served_tops drop constraint if exists served_roles_valid;
alter table ibo_next.served_tops add constraint served_roles_valid
 check(array_position(served_roles,null) is null and cardinality(served_roles)<=30);

create or replace function ibo_next.add_served_top_roles(p_top text,p_date date,p_end_date date,p_track text,p_city text,p_uf text,p_country text,p_roles text[])
returns bigint language plpgsql security definer set search_path='' as $fn$
declare v bigint; normalized text[];
begin
 if p_roles is null or cardinality(p_roles) not between 1 and 30 or array_position(p_roles,null) is not null then
  raise exception 'Funções inválidas';
 end if;
 if exists(
  select 1 from unnest(p_roles) as x(role_name)
  where not exists(select 1 from ibo_next.legend_role_catalog c where c.active and lower(btrim(c.name))=lower(btrim(x.role_name)))
 ) then raise exception 'Funções inválidas'; end if;
 select array_agg(c.name order by lower(c.name),c.id) into normalized
 from ibo_next.legend_role_catalog c
 where c.active and exists(select 1 from unnest(p_roles) as x(role_name) where lower(btrim(x.role_name))=lower(btrim(c.name)));
 if cardinality(normalized) is distinct from cardinality(p_roles) then raise exception 'Funções inválidas'; end if;
 v:=ibo_next.add_served_top_period(p_top,p_date,p_end_date,p_track,p_city,p_uf,p_country);
 update ibo_next.served_tops set served_roles=normalized where id=v;
 return v;
end $fn$;

create or replace function ibo_next.my_served_top_roles()
returns table(id bigint,top text,top_date date,top_end_date date,track text,city text,uf text,country text,served_roles text[])
language sql stable security definer set search_path='' as $fn$
 select t.id,t.top,t.top_date,t.top_end_date,t.track,t.city,t.uf,t.country,s.served_roles
 from ibo_next.my_served_tops() t join ibo_next.served_tops s on s.id=t.id
$fn$;

create or replace function public.ibo_add_served_top_roles(p_top text,p_date date,p_end_date date,p_track text,p_city text,p_uf text,p_country text,p_roles text[])
returns bigint language sql security invoker set search_path='' as $fn$
 select ibo_next.add_served_top_roles(p_top,p_date,p_end_date,p_track,p_city,p_uf,p_country,p_roles)
$fn$;
create or replace function public.ibo_my_served_top_roles()
returns table(id bigint,top text,top_date date,top_end_date date,track text,city text,uf text,country text,served_roles text[])
language sql stable security invoker set search_path='' as $fn$
 select * from ibo_next.my_served_top_roles()
$fn$;

revoke all on function ibo_next.add_served_top_roles(text,date,date,text,text,text,text,text[]),ibo_next.my_served_top_roles(),public.ibo_add_served_top_roles(text,date,date,text,text,text,text,text[]),public.ibo_my_served_top_roles() from public,anon,authenticated;
grant execute on function ibo_next.add_served_top_roles(text,date,date,text,text,text,text,text[]),ibo_next.my_served_top_roles(),public.ibo_add_served_top_roles(text,date,date,text,text,text,text,text[]),public.ibo_my_served_top_roles() to authenticated;
commit;