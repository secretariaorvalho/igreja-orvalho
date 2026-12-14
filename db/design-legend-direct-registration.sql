begin;
-- Direct registration does not create credentials or grant access to an account.
create or replace function ibo_next.legend_register_manage(p_group bigint) returns boolean language sql stable security definer set search_path='' as $fn$
select ibo_next.actor_tier() is not null and (ibo_next.actor_tier() in ('admin','general') or exists(select 1 from ibo_next.legend_managers g where g.user_id=auth.uid() and g.group_id=p_group) or exists(select 1 from public.ministerios d join ibo_next.member_links ml on ml.member_id=d.lider_id join public.membros m on m.id=ml.member_id join ibo_next.legend_groups g on g.id=p_group where ml.user_id=auth.uid() and m.situacao='Ativo' and m.excluido_em is null and lower(btrim(d.nome))='legendários' and lower(btrim(g.name))='legendários ibo'))
$fn$;
create or replace function ibo_next.legend_direct_list() returns table(id bigint,group_id bigint,full_name text,lgnd_number text,top text,top_date date,top_end_date date,track text,city text,uf text,country text,birth_date date,linked boolean) language sql stable security definer set search_path='' as $fn$
select l.id,l.group_id,l.full_name,l.lgnd_number,l.top,l.top_date,l.top_end_date,l.track,l.city,l.uf,l.country,l.birth_date,l.user_id is not null from ibo_next.legend_members l where l.active and ibo_next.legend_register_manage(l.group_id) order by l.full_name,l.id
$fn$;
create or replace function ibo_next.legend_direct_save(p_id bigint,p jsonb) returns bigint language plpgsql security definer set search_path='' as $fn$
declare g bigint;v bigint;d date;e date;b date;n text;old ibo_next.legend_members%rowtype;
begin
 if auth.uid() is null or p is null or jsonb_typeof(p)<>'object' then raise exception 'Acesso negado';end if;
 perform pg_advisory_xact_lock(829015);
 if p_id is null then select min(id) into g from ibo_next.legend_groups where lower(btrim(name))='legendários ibo'; else select * into old from ibo_next.legend_members where id=p_id and active for update;if not found then raise exception 'Cadastro indisponível';end if;g:=old.group_id;end if;
 if g is null or not coalesce(ibo_next.legend_register_manage(g),false) then raise exception 'Acesso negado';end if;
 if old.user_id=auth.uid() and ibo_next.actor_tier()<>'general' then raise exception 'Edição própria exige validação independente';end if;
 d:=nullif(p->>'top_date','')::date;e:=nullif(p->>'top_end_date','')::date;b:=nullif(p->>'birth_date','')::date;n:=btrim(p->>'lgnd_number');
 if d is null or e is null or e<d or e>current_date or b>d or n is null or length(n) not between 1 and 60 or exists(select 1 from unnest(array[p->>'full_name',p->>'top',p->>'track',p->>'city',p->>'country']) x where x is null or length(btrim(x)) not between 1 and 120) or length(p->>'uf')>30 then raise exception 'Dados inválidos';end if;
 if exists(select 1 from ibo_next.legend_members where lower(btrim(lgnd_number))=lower(n) and id is distinct from p_id) then raise exception 'LGND já cadastrado';end if;
 if p_id is null then
 insert into ibo_next.legend_members(group_id,full_name,lgnd_number,top,top_date,top_end_date,track,city,uf,country,birth_date,active) values(g,btrim(p->>'full_name'),n,btrim(p->>'top'),d,e,btrim(p->>'track'),btrim(p->>'city'),nullif(btrim(p->>'uf'),''),btrim(p->>'country'),b,true) returning id into v;
 else
 update ibo_next.legend_members set full_name=btrim(p->>'full_name'),lgnd_number=n,top=btrim(p->>'top'),top_date=d,top_end_date=e,track=btrim(p->>'track'),city=btrim(p->>'city'),uf=nullif(btrim(p->>'uf'),''),country=btrim(p->>'country'),birth_date=b where id=p_id returning id into v;
 end if;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),case when p_id is null then 'legend.direct.create' else 'legend.direct.edit' end,v::text);return v;
end $fn$;
create or replace function public.ibo_legend_direct_list() returns table(id bigint,group_id bigint,full_name text,lgnd_number text,top text,top_date date,top_end_date date,track text,city text,uf text,country text,birth_date date,linked boolean) language sql stable security invoker set search_path='' as $fn$ select * from ibo_next.legend_direct_list() $fn$;
create or replace function public.ibo_legend_direct_save(p_id bigint,p jsonb) returns bigint language sql security invoker set search_path='' as $fn$ select ibo_next.legend_direct_save(p_id,p) $fn$;
create or replace function ibo_next.legend_direct_access() returns boolean language sql stable security definer set search_path='' as $fn$ select exists(select 1 from ibo_next.legend_groups g where ibo_next.legend_register_manage(g.id)) $fn$;
create or replace function public.ibo_legend_direct_access() returns boolean language sql stable security invoker set search_path='' as $fn$ select ibo_next.legend_direct_access() $fn$;
revoke all on function ibo_next.legend_register_manage(bigint),ibo_next.legend_direct_list(),ibo_next.legend_direct_save(bigint,jsonb),ibo_next.legend_direct_access(),public.ibo_legend_direct_list(),public.ibo_legend_direct_save(bigint,jsonb),public.ibo_legend_direct_access() from public,anon,authenticated;
grant execute on function ibo_next.legend_direct_list(),ibo_next.legend_direct_save(bigint,jsonb),ibo_next.legend_direct_access(),public.ibo_legend_direct_list(),public.ibo_legend_direct_save(bigint,jsonb),public.ibo_legend_direct_access() to authenticated;
commit;