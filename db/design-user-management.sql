-- Lote 2: gestão de usuários (9 funções, situação cadastral separada, liderança vinculada a membro,
-- exclusão real de conta). Aditivo: não altera funções, políticas ou grants existentes.
begin;
select pg_catalog.pg_advisory_xact_lock(78260141);

insert into ibo_next.profiles(code,label,reserved) values
 ('vice_lider_celula','Vice-líder de Célula',false),
 ('lider_depto','Líder de Departamento',false),
 ('vice_lider_depto','Vice-líder de Departamento',false)
on conflict(code) do nothing;

create or replace function ibo_next.member_of(p_user uuid) returns bigint
language sql stable security definer set search_path='' as $$
 select l.member_id from ibo_next.member_links l join public.membros m on m.id=l.member_id
 where l.user_id=p_user and m.situacao='Ativo' and m.excluido_em is null
$$;

create or replace function ibo_next.user_function(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare t text; legacy text; mid bigint; sid text; sname text;
begin
 select tier into t from ibo_next.accounts where user_id=p_user;
 select papel into legacy from public.perfis where user_id=p_user;
 if t='general' then return jsonb_build_object('function','administrador_geral'); end if;
 if t='admin' or legacy='admin' then return jsonb_build_object('function','administrador'); end if;
 if legacy in ('secretaria','jornada') then return jsonb_build_object('function',legacy); end if;
 mid:=ibo_next.member_of(p_user);
 if mid is not null then
  select c.id::text,c.nome into sid,sname from public.celulas c where c.lider_id=mid order by c.id limit 1;
  if sid is not null then return jsonb_build_object('function','lider_celula','scope_type','cell','scope_id',sid,'scope_name',sname); end if;
  select c.id::text,c.nome into sid,sname from public.celulas c where c.vice_lider_id=mid order by c.id limit 1;
  if sid is not null then return jsonb_build_object('function','vice_lider_celula','scope_type','cell','scope_id',sid,'scope_name',sname); end if;
  select d.nome into sname from public.ministerios d where d.lider_id=mid and d.nome<>'Nenhum' order by d.nome limit 1;
  if sname is not null then return jsonb_build_object('function','lider_depto','scope_type','dept','scope_id',sname,'scope_name',sname); end if;
  select d.nome into sname from public.ministerios d where d.vice_lider_id=mid and d.nome<>'Nenhum' order by d.nome limit 1;
  if sname is not null then return jsonb_build_object('function','vice_lider_depto','scope_type','dept','scope_id',sname,'scope_name',sname); end if;
 end if;
 if legacy='lider' then return jsonb_build_object('function','lider_celula'); end if;
 return jsonb_build_object('function','membro');
end $$;

create or replace function ibo_next.assignable(p_actor_tier text,p_actor uuid,p_target uuid,p_target_tier text,p_blocked boolean) returns text[]
language sql immutable set search_path='' as $$
 select case
  when p_target_tier is null or p_target=p_actor or p_target_tier='general' or coalesce(p_blocked,false) then array[]::text[]
  when p_actor_tier='general' then array['administrador','secretaria','jornada','lider_celula','vice_lider_celula','lider_depto','vice_lider_depto','membro']
  when p_actor_tier='admin' and p_target_tier='common' then array['secretaria','jornada','lider_celula','vice_lider_celula','lider_depto','vice_lider_depto','membro']
  else array[]::text[]
 end
$$;

create or replace function ibo_next.ensure_profile(p_user uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.perfis where user_id=p_user) then
  insert into public.perfis(user_id,email,papel) select u.id,u.email,'pendente' from auth.users u where u.id=p_user;
 end if;
end $$;

create or replace function ibo_next.refresh_leadership(p_member bigint) returns void
language plpgsql security definer set search_path='' as $$
declare u uuid;
begin
 select user_id into u from ibo_next.member_links where member_id=p_member;
 if u is null then return; end if;
 if not exists(select 1 from public.celulas where lider_id=p_member) then
  delete from ibo_next.assignments where user_id=u and profile_code='lider';
  update public.perfis set papel='pendente',celula_id=null where user_id=u and papel='lider';
 end if;
 if not exists(select 1 from public.celulas where vice_lider_id=p_member) then delete from ibo_next.assignments where user_id=u and profile_code='vice_lider_celula'; end if;
 if not exists(select 1 from public.ministerios where lider_id=p_member) then delete from ibo_next.assignments where user_id=u and profile_code='lider_depto'; end if;
 if not exists(select 1 from public.ministerios where vice_lider_id=p_member) then delete from ibo_next.assignments where user_id=u and profile_code='vice_lider_depto'; end if;
end $$;

create or replace function ibo_next.clear_function_effects(p_user uuid) returns void
language plpgsql security definer set search_path='' as $$
declare mid bigint;
begin
 mid:=ibo_next.member_of(p_user);
 if mid is not null then
  update public.celulas set lider_id=null where lider_id=mid;
  update public.celulas set vice_lider_id=null where vice_lider_id=mid;
  update public.ministerios set lider_id=null where lider_id=mid;
  update public.ministerios set vice_lider_id=null where vice_lider_id=mid;
 end if;
 delete from ibo_next.assignments where user_id=p_user and profile_code in ('secretaria','jornada','lider','vice_lider_celula','lider_depto','vice_lider_depto');
 update public.perfis set papel='pendente',celula_id=null where user_id=p_user and papel in ('secretaria','jornada','lider');
end $$;

create or replace function ibo_next.list_users() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid(); at text:=ibo_next.actor_tier();
begin
 if actor is null or at is null or at not in ('general','admin') then raise exception 'Acesso negado'; end if;
 return coalesce((
  select jsonb_agg(q.x order by q.x->>'email') from (
   select jsonb_build_object(
    'user_id',u.id,
    'email',u.email,
    'nome',coalesce(p.nome,(select m.nome from ibo_next.member_links l join public.membros m on m.id=l.member_id where l.user_id=u.id)),
    'tier',a.tier,
    'blocked',coalesce(a.blocked,false),
    'legacy_role',p.papel,
    'function',ibo_next.user_function(u.id),
    'registration',case
      when coalesce(a.blocked,false) then 'blocked'
      when a.tier in ('general','admin') or p.papel in ('admin','secretaria','jornada','lider')
        or exists(select 1 from ibo_next.member_links l where l.user_id=u.id)
        or exists(select 1 from ibo_next.legend_members lm where lm.user_id=u.id and lm.active) then 'approved'
      when exists(select 1 from ibo_next.member_link_requests r where r.user_id=u.id)
        or exists(select 1 from ibo_next.legend_profile_requests r where r.user_id=u.id) then 'pending'
      else 'incomplete' end,
    'member_linked',exists(select 1 from ibo_next.member_links l where l.user_id=u.id),
    'assignable',to_jsonb(ibo_next.assignable(at,actor,u.id,a.tier,a.blocked)),
    'can_delete',coalesce(at='general' and a.tier='common' and u.id<>actor,false),
    'can_rename',coalesce(u.id=actor or (at='general' and coalesce(a.tier,'common')<>'general') or (at='admin' and a.tier='common'),false),
    'is_self',(u.id=actor)
   ) as x
   from auth.users u
   left join ibo_next.accounts a on a.user_id=u.id
   left join public.perfis p on p.user_id=u.id
  ) q
 ),'[]'::jsonb);
end $$;

create or replace function ibo_next.list_scopes() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or ibo_next.actor_tier() is null or ibo_next.actor_tier() not in ('general','admin') then raise exception 'Acesso negado'; end if;
 return jsonb_build_object(
  'cells',coalesce((select jsonb_agg(jsonb_build_object('id',c.id::text,'nome',c.nome,'lider',ml.nome,'vice',mv.nome) order by c.nome)
    from public.celulas c left join public.membros ml on ml.id=c.lider_id left join public.membros mv on mv.id=c.vice_lider_id),'[]'::jsonb),
  'departments',coalesce((select jsonb_agg(jsonb_build_object('id',d.nome,'nome',d.nome,'lider',ml.nome,'vice',mv.nome) order by d.nome)
    from public.ministerios d left join public.membros ml on ml.id=d.lider_id left join public.membros mv on mv.id=d.vice_lider_id where d.nome<>'Nenhum'),'[]'::jsonb));
end $$;

create or replace function ibo_next.set_user_function(p_target uuid,p_function text,p_scope text,p_replace boolean,p_reason text) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=auth.uid(); at text:=ibo_next.actor_tier(); t ibo_next.accounts%rowtype;
 mid bigint; holder bigint; cell bigint; dept text; code text;
begin
 perform pg_catalog.pg_advisory_xact_lock(78260141);
 if actor is null or at is null or at not in ('general','admin') or p_target is null then raise exception 'Acesso negado'; end if;
 select * into t from ibo_next.accounts where user_id=p_target for update;
 if not found then raise exception 'Alvo inválido'; end if;
 if p_function is null or not (p_function=any(ibo_next.assignable(at,actor,p_target,t.tier,t.blocked))) then raise exception 'Acesso negado'; end if;

 if p_function='administrador' then
  if t.tier='admin' then return jsonb_build_object('ok',true,'unchanged',true); end if;
  perform ibo_next.ensure_profile(p_target);
  perform ibo_next.clear_function_effects(p_target);
  perform ibo_next.direct_admin_decision(p_target,'appoint',p_reason);
  insert into ibo_next.audit(actor,action,subject) values(actor,'user.function.set',p_target::text||':administrador');
  return jsonb_build_object('ok',true);
 end if;

 if t.tier='admin' then perform ibo_next.direct_admin_decision(p_target,'revoke',p_reason); end if;
 perform ibo_next.ensure_profile(p_target);
 perform ibo_next.clear_function_effects(p_target);

 if p_function in ('lider_celula','vice_lider_celula','lider_depto','vice_lider_depto') then
  mid:=ibo_next.member_of(p_target);
  if mid is null then raise exception 'Vincule o usuário a um membro ativo antes de definir uma liderança'; end if;
 end if;

 if p_function in ('lider_celula','vice_lider_celula') then
  begin cell:=p_scope::bigint; exception when others then raise exception 'Selecione uma célula'; end;
  if not exists(select 1 from public.celulas where id=cell) then raise exception 'Selecione uma célula'; end if;
  select case when p_function='lider_celula' then lider_id else vice_lider_id end into holder from public.celulas where id=cell for update;
  if holder is not null and holder<>mid and not coalesce(p_replace,false) then
   raise exception 'OCUPADO:%',(select nome from public.membros where id=holder);
  end if;
  if p_function='lider_celula' then
   update public.celulas set lider_id=mid where id=cell;
   update public.perfis set papel='lider',celula_id=cell where user_id=p_target;
   code:='lider';
  else
   update public.celulas set vice_lider_id=mid where id=cell;
   code:='vice_lider_celula';
  end if;
  if holder is not null and holder<>mid then perform ibo_next.refresh_leadership(holder); end if;
  insert into ibo_next.assignments(user_id,profile_code) values(p_target,code) on conflict do nothing;

 elsif p_function in ('lider_depto','vice_lider_depto') then
  dept:=p_scope;
  if dept is null or dept='Nenhum' or not exists(select 1 from public.ministerios where nome=dept) then raise exception 'Selecione um departamento'; end if;
  select case when p_function='lider_depto' then lider_id else vice_lider_id end into holder from public.ministerios where nome=dept for update;
  if holder is not null and holder<>mid and not coalesce(p_replace,false) then
   raise exception 'OCUPADO:%',(select nome from public.membros where id=holder);
  end if;
  if p_function='lider_depto' then update public.ministerios set lider_id=mid where nome=dept; else update public.ministerios set vice_lider_id=mid where nome=dept; end if;
  if holder is not null and holder<>mid then perform ibo_next.refresh_leadership(holder); end if;
  insert into ibo_next.assignments(user_id,profile_code) values(p_target,p_function) on conflict do nothing;

 elsif p_function in ('secretaria','jornada') then
  update public.perfis set papel=p_function where user_id=p_target;
  insert into ibo_next.assignments(user_id,profile_code) values(p_target,p_function) on conflict do nothing;
 end if;

 update ibo_next.accounts set version=version+1 where user_id=p_target;
 insert into ibo_next.audit(actor,action,subject) values(actor,'user.function.set',p_target::text||':'||p_function||':'||coalesce(p_scope,''));
 return jsonb_build_object('ok',true);
end $$;

create or replace function ibo_next.set_user_name(p_target uuid,p_name text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=auth.uid(); at text:=ibo_next.actor_tier(); tt text; n text:=btrim(coalesce(p_name,''));
begin
 if actor is null or at is null or at not in ('general','admin') or p_target is null then raise exception 'Acesso negado'; end if;
 if length(n) not between 2 and 120 then raise exception 'Nome inválido'; end if;
 select tier into tt from ibo_next.accounts where user_id=p_target;
 if tt is null then raise exception 'Alvo inválido'; end if;
 if not (p_target=actor or (at='general' and tt<>'general') or (at='admin' and tt='common')) then raise exception 'Acesso negado'; end if;
 perform ibo_next.ensure_profile(p_target);
 update public.perfis set nome=n where user_id=p_target;
 insert into ibo_next.audit(actor,action,subject) values(actor,'user.name.set',p_target::text);
 return true;
end $$;

create or replace function ibo_next.delete_user_account(p_target uuid) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=auth.uid(); t ibo_next.accounts%rowtype;
begin
 perform pg_catalog.pg_advisory_xact_lock(78260141);
 if actor is null or ibo_next.actor_tier() is distinct from 'general' or p_target is null or p_target=actor then raise exception 'Acesso negado'; end if;
 select * into t from ibo_next.accounts where user_id=p_target for update;
 if not found then raise exception 'Alvo inválido'; end if;
 if t.tier<>'common' then raise exception 'Revogue a administração antes de excluir a conta'; end if;
 if exists(select 1 from ibo_next.member_links where user_id=p_target) then raise exception 'Conta vinculada a um membro: mantenha o acesso bloqueado'; end if;
 begin
  delete from ibo_next.notifications where recipient=p_target;
  delete from ibo_next.assignments where user_id=p_target;
  delete from ibo_next.overrides where user_id=p_target;
  delete from auth.sessions where user_id=p_target;
  delete from public.perfis where user_id=p_target;
  delete from ibo_next.accounts where user_id=p_target;
  delete from auth.users where id=p_target;
 exception when foreign_key_violation then
  raise exception 'Conta possui registros vinculados: mantenha o acesso bloqueado';
 end;
 insert into ibo_next.audit(actor,action,subject) values(actor,'user.account.delete',p_target::text);
 return true;
end $$;

create or replace function public.ibo_list_users() returns jsonb language sql stable security invoker set search_path='' as $$ select ibo_next.list_users() $$;
create or replace function public.ibo_list_scopes() returns jsonb language sql stable security invoker set search_path='' as $$ select ibo_next.list_scopes() $$;
create or replace function public.ibo_set_user_function(p_target uuid,p_function text,p_scope text,p_replace boolean,p_reason text) returns jsonb language sql volatile security invoker set search_path='' as $$ select ibo_next.set_user_function(p_target,p_function,p_scope,p_replace,p_reason) $$;
create or replace function public.ibo_set_user_name(p_target uuid,p_name text) returns boolean language sql volatile security invoker set search_path='' as $$ select ibo_next.set_user_name(p_target,p_name) $$;
create or replace function public.ibo_delete_user_account(p_target uuid) returns boolean language sql volatile security invoker set search_path='' as $$ select ibo_next.delete_user_account(p_target) $$;

revoke all on function
 ibo_next.member_of(uuid),ibo_next.user_function(uuid),ibo_next.assignable(text,uuid,uuid,text,boolean),ibo_next.ensure_profile(uuid),
 ibo_next.refresh_leadership(bigint),ibo_next.clear_function_effects(uuid),ibo_next.list_users(),ibo_next.list_scopes(),
 ibo_next.set_user_function(uuid,text,text,boolean,text),ibo_next.set_user_name(uuid,text),ibo_next.delete_user_account(uuid),
 public.ibo_list_users(),public.ibo_list_scopes(),public.ibo_set_user_function(uuid,text,text,boolean,text),public.ibo_set_user_name(uuid,text),public.ibo_delete_user_account(uuid)
 from public,anon,authenticated;
grant execute on function
 ibo_next.list_users(),ibo_next.list_scopes(),ibo_next.set_user_function(uuid,text,text,boolean,text),ibo_next.set_user_name(uuid,text),ibo_next.delete_user_account(uuid),
 public.ibo_list_users(),public.ibo_list_scopes(),public.ibo_set_user_function(uuid,text,text,boolean,text),public.ibo_set_user_name(uuid,text),public.ibo_delete_user_account(uuid)
 to authenticated;
commit;
