begin;
alter table public.ministerios add column if not exists vice_lider_id bigint references public.membros(id) on delete set null;
alter table public.ministerios add constraint ministry_distinct_leaders check(lider_id is null or vice_lider_id is null or lider_id<>vice_lider_id);
create function ibo_next.check_ministry_vice() returns trigger language plpgsql security definer set search_path='' as $fn$
begin
 if tg_op='UPDATE' and new.vice_lider_id is not distinct from old.vice_lider_id then return new; end if;
 if new.vice_lider_id is not null and (new.nome='Nenhum' or not exists(select 1 from public.membros m where m.id=new.vice_lider_id and m.situacao='Ativo' and m.excluido_em is null)) then raise exception 'Selecione um membro ativo como vice-líder.'; end if;
 return new;
end $fn$;
create trigger ibo_ministry_vice_check before insert or update of vice_lider_id on public.ministerios for each row execute function ibo_next.check_ministry_vice();
revoke all on function ibo_next.check_ministry_vice() from public,anon,authenticated;
update ibo_next.profiles set label='Líder de Célula' where code='lider';
insert into ibo_next.profiles(code,label,reserved) values ('vice_lider_celula','Vice-líder de Célula',false),('lider_depto','Líder de Departamento',false),('vice_lider_depto','Vice-líder de Departamento',false) on conflict(code) do nothing;
-- Scoped permissions are intentionally separate from legacy global permission codes.
insert into ibo_next.profile_permissions(profile_code,permission)
select p,c from (values ('lider'),('vice_lider_celula')) x(p) cross join (values ('cell.members.read'),('cell.birthdays.read'),('cell.stats.read')) y(c) on conflict do nothing;
insert into ibo_next.profile_permissions(profile_code,permission)
select p,c from (values ('lider_depto'),('vice_lider_depto')) x(p) cross join (values ('dept.members.read'),('dept.birthdays.read'),('dept.stats.read')) y(c) on conflict do nothing;
-- Resolve scope from verified member links and current leadership, never from a client claim.
create function ibo_next.my_leadership_scopes() returns table(profile_code text,scope_type text,scope_id text,scope_name text) language sql stable security definer set search_path='' as $fn$
 with actor as (select l.member_id from ibo_next.member_links l join public.membros m on m.id=l.member_id where l.user_id=auth.uid() and ibo_next.actor_tier() is not null and m.situacao='Ativo' and m.excluido_em is null)
 select 'lider'::text,'cell'::text,c.id::text,c.nome from public.celulas c join actor a on c.lider_id=a.member_id
 union all select 'vice_lider_celula','cell',c.id::text,c.nome from public.celulas c join actor a on c.vice_lider_id=a.member_id
 union all select 'lider_depto','dept',d.nome,d.nome from public.ministerios d join actor a on d.lider_id=a.member_id where d.nome<>'Nenhum'
 union all select 'vice_lider_depto','dept',d.nome,d.nome from public.ministerios d join actor a on d.vice_lider_id=a.member_id where d.nome<>'Nenhum'
$fn$;
create function ibo_next.leadership_members(p_profile text,p_scope text) returns table(member_id bigint,full_name text) language plpgsql stable security definer set search_path='' as $fn$
begin
 if not exists(select 1 from ibo_next.my_leadership_scopes() s join ibo_next.profile_permissions p on p.profile_code=s.profile_code and p.permission=s.scope_type||'.members.read' where s.profile_code=p_profile and s.scope_id=p_scope) then raise exception 'Acesso negado';end if;
 return query select m.id,m.nome from public.membros m where m.situacao='Ativo' and m.excluido_em is null and ((p_profile in ('lider','vice_lider_celula') and m.celula_id::text=p_scope) or (p_profile in ('lider_depto','vice_lider_depto') and m.ministerio=p_scope)) order by m.nome,m.id;
end $fn$;
create function public.ibo_my_leadership_scopes() returns table(profile_code text,scope_type text,scope_id text,scope_name text) language sql stable security invoker set search_path='' as $fn$ select * from ibo_next.my_leadership_scopes() $fn$;
create function public.ibo_leadership_members(p_profile text,p_scope text) returns table(member_id bigint,full_name text) language sql stable security invoker set search_path='' as $fn$ select * from ibo_next.leadership_members(p_profile,p_scope) $fn$;
revoke all on function ibo_next.my_leadership_scopes(),ibo_next.leadership_members(text,text),public.ibo_my_leadership_scopes(),public.ibo_leadership_members(text,text) from public,anon,authenticated;
grant execute on function ibo_next.my_leadership_scopes(),ibo_next.leadership_members(text,text),public.ibo_my_leadership_scopes(),public.ibo_leadership_members(text,text) to authenticated;
commit;
