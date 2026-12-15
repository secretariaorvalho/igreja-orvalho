-- Lote 1: jornada de cadastro (conta criada, dados pessoais, solicitação enviada).
-- Aditivo e compatível com a versão publicada. Não altera funções, grants ou políticas existentes.
-- Ordem: este arquivo é independente; executar depois das estruturas ibo_next já aplicadas.
begin;
select pg_catalog.pg_advisory_xact_lock(78260141);

-- 1) Intenção de jornada. Serve apenas para decidir qual formulário mostrar; não concede permissão.
create table if not exists ibo_next.registration_intents (
 user_id uuid primary key references auth.users(id) on delete cascade,
 journey text not null check (journey in ('membro','legendario')),
 updated_at timestamptz not null default now()
);
alter table ibo_next.registration_intents enable row level security;
revoke all on ibo_next.registration_intents from public,anon,authenticated;

-- 2) Toda conta nova nasce com a linha de acesso comum (sem permissões adicionais).
create or replace function ibo_next.ensure_account_on_signup() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into ibo_next.accounts(user_id,tier) values(new.id,'common') on conflict(user_id) do nothing;
 return new;
exception when others then
 -- O cadastro nunca deve falhar por causa desta rotina; ibo_registration_state() refaz a linha.
 raise warning 'ibo_ensure_account: %',sqlerrm;
 return new;
end $$;
revoke all on function ibo_next.ensure_account_on_signup() from public,anon,authenticated;
drop trigger if exists ibo_ensure_account on auth.users;
create trigger ibo_ensure_account after insert on auth.users for each row execute function ibo_next.ensure_account_on_signup();

-- 3) Contas já existentes sem linha de acesso. Administradores legados sem mapeamento NÃO são tocados.
do $$ declare n_new integer; n_admin integer; begin
 insert into ibo_next.accounts(user_id,tier)
 select u.id,'common' from auth.users u
 where not exists(select 1 from ibo_next.accounts a where a.user_id=u.id)
 and not exists(select 1 from public.perfis p where p.user_id=u.id and p.papel='admin');
 get diagnostics n_new=row_count;
 select count(*) into n_admin from auth.users u join public.perfis p on p.user_id=u.id
 where p.papel='admin' and not exists(select 1 from ibo_next.accounts a where a.user_id=u.id);
 raise notice 'Contas comuns criadas: %. Administradores legados sem mapeamento (revisar manualmente): %.',n_new,n_admin;
end $$;

-- 4) Garante a linha de acesso comum da própria sessão; nunca cobre administrador legado sem mapeamento.
create or replace function ibo_next.ensure_my_account(p_user uuid) returns ibo_next.accounts
language plpgsql volatile security definer set search_path='' as $$
declare acc ibo_next.accounts%rowtype;
begin
 select * into acc from ibo_next.accounts where user_id=p_user;
 if found then return acc; end if;
 if exists(select 1 from public.perfis where user_id=p_user and papel='admin') then raise exception 'Conta administrativa sem mapeamento'; end if;
 insert into ibo_next.accounts(user_id,tier) values(p_user,'common') on conflict(user_id) do nothing;
 select * into acc from ibo_next.accounts where user_id=p_user;
 return acc;
end $$;
revoke all on function ibo_next.ensure_my_account(uuid) from public,anon,authenticated;

-- 5) Estado cadastral da própria pessoa. Tudo calculado no servidor a partir da sessão ativa.
create or replace function ibo_next.registration_state() returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare u uuid:=auth.uid(); acc ibo_next.accounts%rowtype; legacy text; intent text;
 m_linked boolean; m_pending boolean; l_approved boolean; l_pending boolean; staff boolean; st text; j text;
begin
 if u is null or not exists(select 1 from auth.sessions s where s.user_id=u and s.id::text=(auth.jwt()->>'session_id')) then raise exception 'Acesso negado'; end if;
 select papel into legacy from public.perfis where user_id=u;
 acc:=ibo_next.ensure_my_account(u);
 if acc.blocked then
  return jsonb_build_object('state','blocked','tier',acc.tier,'blocked',true,'journey',null,'member_linked',false,'member_pending',false,'legend_approved',false,'legend_pending',false,'legacy_role',legacy);
 end if;
 select journey into intent from ibo_next.registration_intents where user_id=u;
 m_linked:=exists(select 1 from ibo_next.member_links where user_id=u);
 m_pending:=exists(select 1 from ibo_next.member_link_requests where user_id=u);
 l_approved:=exists(select 1 from ibo_next.legend_members where user_id=u and active);
 l_pending:=exists(select 1 from ibo_next.legend_profile_requests where user_id=u);
 staff:=acc.tier in ('general','admin') or legacy in ('secretaria','jornada','lider');
 st:=case when staff or m_linked or l_approved then 'approved' when m_pending or l_pending then 'pending' else 'incomplete' end;
 j:=coalesce(intent,case when l_pending or l_approved then 'legendario' when m_pending or m_linked then 'membro' end);
 return jsonb_build_object('state',st,'tier',acc.tier,'blocked',false,'journey',j,'member_linked',m_linked,'member_pending',m_pending,'legend_approved',l_approved,'legend_pending',l_pending,'legacy_role',legacy);
end $$;

create or replace function ibo_next.set_registration_journey(p_journey text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or not exists(select 1 from auth.sessions s where s.user_id=u and s.id::text=(auth.jwt()->>'session_id')) then raise exception 'Acesso negado'; end if;
 if p_journey is null or p_journey not in ('membro','legendario') then raise exception 'Jornada inválida'; end if;
 if (ibo_next.ensure_my_account(u)).blocked then raise exception 'Acesso negado'; end if;
 insert into ibo_next.registration_intents(user_id,journey) values(u,p_journey)
 on conflict(user_id) do update set journey=excluded.journey,updated_at=now();
 return true;
end $$;

create or replace function public.ibo_registration_state() returns jsonb
language sql volatile security invoker set search_path='' as $$ select ibo_next.registration_state() $$;
create or replace function public.ibo_set_registration_journey(p_journey text) returns boolean
language sql volatile security invoker set search_path='' as $$ select ibo_next.set_registration_journey(p_journey) $$;

revoke all on function ibo_next.registration_state(),ibo_next.set_registration_journey(text),public.ibo_registration_state(),public.ibo_set_registration_journey(text) from public,anon,authenticated;
grant execute on function ibo_next.registration_state(),ibo_next.set_registration_journey(text),public.ibo_registration_state(),public.ibo_set_registration_journey(text) to authenticated;
commit;
