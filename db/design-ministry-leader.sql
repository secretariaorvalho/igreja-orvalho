begin;
alter table public.ministerios add column if not exists lider_id bigint references public.membros(id) on delete set null;
create or replace function ibo_next.check_ministry_leader() returns trigger language plpgsql security definer set search_path='' as $fn$
begin
 if tg_op='UPDATE' and new.lider_id is not distinct from old.lider_id then return new; end if;
 if new.lider_id is not null and (new.nome='Nenhum' or not exists(select 1 from public.membros m where m.id=new.lider_id and m.situacao='Ativo' and m.excluido_em is null)) then raise exception 'Selecione um membro ativo para liderar o ministério.'; end if;
 return new;
end $fn$;
create trigger ibo_ministry_leader_check before insert or update of lider_id on public.ministerios for each row execute function ibo_next.check_ministry_leader();
revoke all on function ibo_next.check_ministry_leader() from public,anon,authenticated;
commit;
