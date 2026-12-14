-- Candidate cutover guard. Never apply before verified account mapping and rollback plan.
-- All legacy role changes involving admin must use a reviewed privileged transaction.
begin;
create function ibo_next.guard_legacy_admin() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 perform pg_catalog.pg_advisory_xact_lock(78260141);
 if tg_op='INSERT' then
   if new.papel='admin' then raise exception 'Nomeação exige aprovação pelo novo fluxo'; end if;
   return new;
 elsif tg_op='DELETE' then
   if old.papel='admin' or exists(select 1 from ibo_next.accounts a where a.user_id=old.user_id and a.tier in ('admin','general')) then raise exception 'Revogação exige aprovação pelo novo fluxo'; end if;
   return old;
 else
   if new.user_id is distinct from old.user_id then raise exception 'Identidade imutável'; end if;
   if (old.papel is distinct from new.papel and (old.papel='admin' or new.papel='admin'))
      or (exists(select 1 from ibo_next.accounts a where a.user_id=old.user_id and a.tier in ('admin','general')) and new.papel is distinct from old.papel) then
      raise exception 'Alteração privilegiada exige aprovação pelo novo fluxo';
   end if;
   return new;
 end if;
end $$;
create trigger ibo_guard_legacy_admin before insert or update or delete on public.perfis
for each row execute function ibo_next.guard_legacy_admin();
revoke all on function ibo_next.guard_legacy_admin() from public,anon,authenticated;
revoke truncate,trigger,references on public.perfis,public.permissoes_acesso from anon,authenticated;
-- Intentionally fail closed on legacy admin mutations. A synchronized cutover
-- transaction still needs implementation; do not install this guard alone.
commit;
