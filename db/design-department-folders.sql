-- Separate personal department membership from administrative management scope.
create function ibo_next.department_folders() returns table(department text,is_member boolean,can_manage boolean)
language sql stable security definer set search_path='' as $$
 select d.nome, ibo_next.notice_recipient(auth.uid(),'dept:'||d.nome,null,false), ibo_next.training_manage(d.nome)
 from public.ministerios d
 where d.nome<>'Nenhum' and auth.uid() is not null and ibo_next.actor_tier() is not null
 and (ibo_next.notice_recipient(auth.uid(),'dept:'||d.nome,null,false) or ibo_next.training_manage(d.nome))
 order by d.nome
$$;
create function public.ibo_department_folders() returns table(department text,is_member boolean,can_manage boolean)
language sql stable security invoker set search_path='' as $$ select * from ibo_next.department_folders() $$;
revoke all on function ibo_next.department_folders(),public.ibo_department_folders() from public,anon,authenticated;
grant execute on function ibo_next.department_folders(),public.ibo_department_folders() to authenticated;
