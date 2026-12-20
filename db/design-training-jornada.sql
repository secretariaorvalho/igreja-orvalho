create or replace function ibo_next.training_manage(p_department text) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null
 and exists(select 1 from public.ministerios d where d.nome=p_department and d.nome<>'Nenhum')
 and (
 coalesce(ibo_next.actor_tier() in ('admin','general'),false)
 or (ibo_next.actor_tier() is not null and exists(select 1 from ibo_next.assignments a where a.user_id=auth.uid() and a.profile_code='jornada'))
 or exists(select 1 from ibo_next.my_leadership_scopes() s where s.scope_type='dept' and s.scope_id=p_department and s.profile_code in ('lider_depto','vice_lider_depto'))
 )
$$;
revoke all on function ibo_next.training_manage(text) from public,anon,authenticated;
