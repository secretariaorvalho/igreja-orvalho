begin;
create table if not exists ibo_next.legend_role_catalog (
 id bigint generated always as identity primary key,
 name text not null check(length(btrim(name)) between 1 and 80),
 active boolean not null default true
);
create unique index if not exists legend_role_catalog_name_unique on ibo_next.legend_role_catalog(lower(btrim(name)));
alter table ibo_next.legend_role_catalog enable row level security;
revoke all on ibo_next.legend_role_catalog from public,anon,authenticated;
insert into ibo_next.legend_role_catalog(name) values
 ('ADM'),('Eventos'),('Hakunas'),('Intercessão'),('Logística'),('Louvor'),('Mídia'),('Segurança'),('Voz')
on conflict(lower(btrim(name))) do nothing;

create or replace function ibo_next.legend_role_list()
returns table(id bigint,name text,active boolean)
language sql stable security definer set search_path='' as $fn$
 select c.id,c.name,c.active
 from ibo_next.legend_role_catalog c
 where ibo_next.actor_tier() is not null
   and (c.active or exists(select 1 from ibo_next.legend_groups g where ibo_next.legend_register_manage(g.id)))
 order by c.name
$fn$;

create or replace function ibo_next.legend_role_save(p_id bigint,p_name text,p_active boolean)
returns bigint language plpgsql security definer set search_path='' as $fn$
declare v bigint; oldname text;
begin
 if auth.uid() is null or not exists(select 1 from ibo_next.legend_groups g where ibo_next.legend_register_manage(g.id)) then raise exception 'Acesso negado'; end if;
 if p_name is null or length(btrim(p_name)) not between 1 and 80 or p_active is null then raise exception 'Função inválida'; end if;
 perform pg_advisory_xact_lock(829016);
 if p_id is null then
  insert into ibo_next.legend_role_catalog(name,active) values(btrim(p_name),p_active)
  on conflict(lower(btrim(name))) do update set active=excluded.active returning id into v;
 else
  select name into oldname from ibo_next.legend_role_catalog where id=p_id for update;
  if not found then raise exception 'Função indisponível'; end if;
  if lower(btrim(oldname))<>lower(btrim(p_name)) then
   -- Preserve historical labels; the replacement is a separate catalog entry.
   update ibo_next.legend_role_catalog set active=false where id=p_id;
   insert into ibo_next.legend_role_catalog(name,active) values(btrim(p_name),p_active)
   on conflict(lower(btrim(name))) do update set active=excluded.active returning id into v;
  else
   update ibo_next.legend_role_catalog set active=p_active where id=p_id returning id into v;
  end if;
 end if;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'legend.role.save',v::text);
 return v;
end $fn$;

create or replace function public.ibo_legend_role_list()
returns table(id bigint,name text,active boolean)
language sql stable security invoker set search_path='' as $fn$
 select * from ibo_next.legend_role_list()
$fn$;
create or replace function public.ibo_legend_role_save(p_id bigint,p_name text,p_active boolean)
returns bigint language sql security invoker set search_path='' as $fn$
 select ibo_next.legend_role_save(p_id,p_name,p_active)
$fn$;

revoke all on function ibo_next.legend_role_list(),ibo_next.legend_role_save(bigint,text,boolean),public.ibo_legend_role_list(),public.ibo_legend_role_save(bigint,text,boolean) from public,anon,authenticated;
grant execute on function ibo_next.legend_role_list(),ibo_next.legend_role_save(bigint,text,boolean),public.ibo_legend_role_list(),public.ibo_legend_role_save(bigint,text,boolean) to authenticated;
commit;
