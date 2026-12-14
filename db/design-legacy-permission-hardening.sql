-- Candidate for cutover; NOT applied.
begin;
-- Harden legacy permission RPC: null role must never pass authorization.
create or replace function public.salvar_permissoes(p_papel text,p_permissoes text[]) returns void
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or ibo_next.actor_tier() is distinct from 'general' then
  raise exception 'Apenas o Administrador Geral configura os acessos legados.';
 end if;
 if p_papel is null or p_papel not in ('secretaria','jornada','lider') then raise exception 'Este acesso não pode ser configurado.'; end if;
 if exists(select 1 from unnest(coalesce(p_permissoes,'{}')) x where x is null or x <> all(public.codigos_permissao())) then raise exception 'Permissão desconhecida.'; end if;
 delete from public.permissoes_acesso where papel=p_papel;
 insert into public.permissoes_acesso(papel,permissao) select p_papel,x from (select distinct unnest(coalesce(p_permissoes,'{}')) x)t;
 delete from ibo_next.profile_permissions where profile_code=p_papel;
 insert into ibo_next.profile_permissions(profile_code,permission) select p_papel,x from (select distinct unnest(coalesce(p_permissoes,'{}')) x)t;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'legacy.permissions.update',p_papel);
end $$;
revoke all on function public.salvar_permissoes(text,text[]) from public,anon;
grant execute on function public.salvar_permissoes(text,text[]) to authenticated;
-- Invoker bridge for caller authorization; intentionally not granted until cutover.
create function public.ibo_can_create_common_user() returns boolean
language sql stable security invoker set search_path='' as $$
 select coalesce(ibo_next.actor_tier() in ('admin','general'),false)
$$;
revoke all on function public.ibo_can_create_common_user() from public,anon,authenticated;
commit;
