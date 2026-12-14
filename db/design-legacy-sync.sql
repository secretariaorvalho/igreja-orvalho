-- Candidate synchronization; install only together with guard and validated account mapping.
begin;
create table ibo_next.legacy_admin_sync (
 user_id uuid primary key references ibo_next.accounts(user_id),
 previous_role text not null check(previous_role in ('pendente','secretaria','jornada','lider'))
);
alter table ibo_next.legacy_admin_sync enable row level security;
revoke all on ibo_next.legacy_admin_sync from public,anon,authenticated;
-- Private one-use authorization row. Cannot be set by API users or service_role.
create table ibo_next.legacy_change_ticket (
 tx bigint not null,user_id uuid not null,old_role text not null,new_role text not null,
 primary key(tx,user_id)
);
alter table ibo_next.legacy_change_ticket enable row level security;
revoke all on ibo_next.legacy_change_ticket from public,anon,authenticated,service_role;
create or replace function ibo_next.guard_legacy_admin() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 perform pg_catalog.pg_advisory_xact_lock(78260141);
 if tg_op='INSERT' then
  if new.papel='admin' then raise exception 'Nomeação exige aprovação pelo novo fluxo'; end if;
  return new;
 elsif tg_op='DELETE' then
  if old.papel='admin' or exists(select 1 from ibo_next.accounts a where a.user_id=old.user_id and a.tier in ('admin','general')) then raise exception 'Revogação exige aprovação pelo novo fluxo'; end if;
  return old;
 end if;
 if new.user_id is distinct from old.user_id then raise exception 'Identidade imutável'; end if;
 if old.papel is distinct from new.papel and (old.papel='admin' or new.papel='admin' or exists(select 1 from ibo_next.accounts a where a.user_id=old.user_id and a.tier in ('admin','general'))) then
  delete from ibo_next.legacy_change_ticket where tx=pg_catalog.txid_current() and user_id=old.user_id and old_role=old.papel and new_role=new.papel;
  if not found then raise exception 'Alteração privilegiada exige aprovação pelo novo fluxo'; end if;
 end if;
 return new;
end $$;
create function ibo_next.sync_approved_tier() returns trigger
language plpgsql security definer set search_path='' as $$
declare prior text; desired text;
begin
 if old.tier=new.tier then return new; end if;
 perform pg_catalog.pg_advisory_xact_lock(78260141);
 if old.tier='general' or new.tier='general' then raise exception 'Administrador Geral exige procedimento separado'; end if;
 select papel into prior from public.perfis where user_id=new.user_id for update;
 if not found then raise exception 'Perfil legado ausente'; end if;
 if new.tier='admin' then
  if prior not in ('pendente','secretaria','jornada','lider') then raise exception 'Perfil legado inconsistente'; end if;
  insert into ibo_next.legacy_admin_sync values(new.user_id,prior);
  desired:='admin';
 elsif old.tier='admin' then
  if prior<>'admin' then raise exception 'Perfil legado inconsistente'; end if;
  delete from ibo_next.legacy_admin_sync where user_id=new.user_id returning previous_role into desired;
  if not found then raise exception 'Papel anterior não verificado'; end if;
 else raise exception 'Transição inválida';
 end if;
 insert into ibo_next.legacy_change_ticket values(pg_catalog.txid_current(),new.user_id,prior,desired);
 update public.perfis set papel=desired where user_id=new.user_id;
 if exists(select 1 from ibo_next.legacy_change_ticket where tx=pg_catalog.txid_current() and user_id=new.user_id) then raise exception 'Barreira de sincronização ausente'; end if;
 return new;
end $$;
create trigger ibo_sync_approved_tier after update of tier on ibo_next.accounts for each row execute function ibo_next.sync_approved_tier();
revoke all on function ibo_next.sync_approved_tier(),ibo_next.guard_legacy_admin() from public,anon,authenticated,service_role;
commit;
