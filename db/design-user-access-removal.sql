create or replace function ibo_next.remove_user_access(p_target uuid) returns boolean language plpgsql security definer set search_path='' as $$
declare t ibo_next.accounts%rowtype; prior text;
begin
 perform pg_catalog.pg_advisory_xact_lock(78260141);
 if auth.uid() is null or ibo_next.actor_tier() is distinct from 'general' or p_target is null or p_target=auth.uid() then raise exception 'Acesso negado'; end if;
 select * into t from ibo_next.accounts where user_id=p_target for update;
 if not found or t.blocked or t.tier='general' then raise exception 'Alvo inválido'; end if;
 if t.tier='admin' then perform ibo_next.direct_admin_decision(p_target,'revoke','Remoção de acesso confirmada pelo Administrador Geral'); end if;
 select papel into prior from public.perfis where user_id=p_target for update;
 if prior='admin' then raise exception 'Perfil privilegiado inconsistente'; end if;
 update ibo_next.accounts set blocked=true,version=version+1 where user_id=p_target;
 delete from public.perfis where user_id=p_target;
 update auth.users set banned_until='infinity'::timestamptz where id=p_target;
 delete from auth.sessions where user_id=p_target;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'user.access.remove',p_target::text);
 return true;
end $$;
create or replace function public.ibo_remove_user_access(p_target uuid) returns boolean language sql security invoker set search_path='' as $$ select ibo_next.remove_user_access(p_target) $$;
revoke all on function ibo_next.remove_user_access(uuid),public.ibo_remove_user_access(uuid) from public,anon,authenticated;
grant execute on function ibo_next.remove_user_access(uuid),public.ibo_remove_user_access(uuid) to authenticated;