begin;
create or replace function ibo_next.edit_served_top(p_id bigint,p_top text,p_date date,p_end_date date,p_track text,p_city text,p_uf text,p_country text,p_roles text[])
returns boolean language plpgsql security definer set search_path='' as $fn$
declare v bigint; normalized text[];
begin
 if ibo_next.actor_tier() is null then raise exception 'Acesso negado'; end if;
 select id into v from ibo_next.legend_members where user_id=auth.uid() and active for update;
 if not found then raise exception 'Acesso negado'; end if;
 if p_date is null or p_end_date is null or p_end_date<p_date or p_end_date>current_date or exists(select 1 from unnest(array[p_top,p_track,p_city,p_country]) s where s is null or length(btrim(s)) not between 1 and 120) or length(p_uf)>30 then raise exception 'Dados inválidos'; end if;
 if p_roles is null or cardinality(p_roles) not between 1 and 30 or array_position(p_roles,null) is not null then raise exception 'Funções inválidas'; end if;
 if exists(
  select 1 from unnest(p_roles) as x(role_name)
  where not exists(select 1 from ibo_next.legend_role_catalog c where c.active and lower(btrim(c.name))=lower(btrim(x.role_name)))
 ) then raise exception 'Funções inválidas'; end if;
 select array_agg(c.name order by lower(c.name),c.id) into normalized
 from ibo_next.legend_role_catalog c
 where c.active and exists(select 1 from unnest(p_roles) as x(role_name) where lower(btrim(x.role_name))=lower(btrim(c.name)));
 if cardinality(normalized) is distinct from cardinality(p_roles) then raise exception 'Funções inválidas'; end if;
 update ibo_next.served_tops set top=btrim(p_top),top_date=p_date,top_end_date=p_end_date,track=btrim(p_track),city=btrim(p_city),uf=nullif(btrim(p_uf),''),country=btrim(p_country),served_roles=normalized where id=p_id and legend_id=v;
 if not found then return false; end if;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'legend.top.edit',p_id::text);
 return true;
end $fn$;

create or replace function ibo_next.delete_served_top(p_id bigint) returns boolean language plpgsql security definer set search_path='' as $fn$
declare v bigint;
begin
 if ibo_next.actor_tier() is null then raise exception 'Acesso negado'; end if;
 select id into v from ibo_next.legend_members where user_id=auth.uid() and active for update;
 if not found then raise exception 'Acesso negado'; end if;
 delete from ibo_next.served_tops where id=p_id and legend_id=v;
 if not found then return false; end if;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'legend.top.delete',p_id::text);
 return true;
end $fn$;

create or replace function public.ibo_edit_served_top(p_id bigint,p_top text,p_date date,p_end_date date,p_track text,p_city text,p_uf text,p_country text,p_roles text[])
returns boolean language sql security invoker set search_path='' as $fn$
 select ibo_next.edit_served_top(p_id,p_top,p_date,p_end_date,p_track,p_city,p_uf,p_country,p_roles)
$fn$;
create or replace function public.ibo_delete_served_top(p_id bigint)
returns boolean language sql security invoker set search_path='' as $fn$
 select ibo_next.delete_served_top(p_id)
$fn$;

revoke all on function ibo_next.edit_served_top(bigint,text,date,date,text,text,text,text,text[]),ibo_next.delete_served_top(bigint),public.ibo_edit_served_top(bigint,text,date,date,text,text,text,text,text[]),public.ibo_delete_served_top(bigint) from public,anon,authenticated;
grant execute on function ibo_next.edit_served_top(bigint,text,date,date,text,text,text,text,text[]),ibo_next.delete_served_top(bigint),public.ibo_edit_served_top(bigint,text,date,date,text,text,text,text,text[]),public.ibo_delete_served_top(bigint) to authenticated;
commit;