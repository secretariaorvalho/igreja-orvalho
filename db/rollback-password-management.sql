-- Rollback do Lote 3. Restaura as funções de papel ao corpo original e remove as funções e a tabela novas.
-- Atenção: usuários com troca pendente deixam de ser bloqueados ao executar este rollback.
begin;
create or replace function ibo_next.actor_tier() returns text language sql stable security definer set search_path='' as $$
 select a.tier from ibo_next.accounts a join auth.sessions s on s.user_id=a.user_id
 where a.user_id=(select auth.uid()) and not a.blocked and s.id::text=(select auth.jwt()->>'session_id') $$;
create or replace function public.papel_atual() returns text language sql stable security definer set search_path='public' as $$ select papel from public.perfis where user_id = auth.uid() $$;
create or replace function public.e_lider() returns boolean language sql stable security definer set search_path='public' as $$ select coalesce((select pf.papel = 'lider' from public.perfis pf where pf.user_id = auth.uid()), false) $$;
create or replace function public.celula_do_lider() returns bigint language sql stable security definer set search_path='public' as $$ select pf.celula_id from public.perfis pf where pf.user_id = auth.uid() and pf.papel = 'lider' $$;
create or replace function public.tem_permissao(p text) returns boolean language sql stable security definer set search_path='public' as $$
 select coalesce(( select case when pf.papel = 'admin' then true else exists (select 1 from public.permissoes_acesso pa where pa.papel = pf.papel and pa.permissao = p) end from public.perfis pf where pf.user_id = auth.uid() ), false) $$;
drop function if exists public.ibo_authorize_password_reset(uuid);
drop function if exists public.ibo_prepare_password_reset(uuid,uuid);
drop function if exists public.ibo_cancel_password_reset(uuid);
drop function if exists public.ibo_finish_password_reset(uuid,uuid);
drop function if exists public.ibo_password_state();
drop function if exists public.ibo_complete_password_change();
drop function if exists ibo_next.authorize_password_reset(uuid);
drop function if exists ibo_next.prepare_password_reset(uuid,uuid);
drop function if exists ibo_next.cancel_password_reset(uuid);
drop function if exists ibo_next.finish_password_reset(uuid,uuid);
drop function if exists ibo_next.password_state();
drop function if exists ibo_next.complete_password_change();
drop function if exists ibo_next.can_reset_password(uuid,uuid);
drop table if exists ibo_next.password_flags;
commit;
