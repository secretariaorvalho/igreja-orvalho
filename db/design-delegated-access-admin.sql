begin;
create or replace function public.salvar_permissoes(p_papel text,p_permissoes text[]) returns void
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or coalesce(ibo_next.actor_tier(),'') not in ('general','admin') then
  raise exception 'Apenas administradores configuram os acessos delegados.';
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
commit;
