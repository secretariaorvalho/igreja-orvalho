-- Reversão do Lote 1 (jornada de cadastro).
-- ORDEM: primeiro publique a versão anterior do site (Cloudflare Pages > Deployments > Rollback),
-- depois execute este arquivo. A versão anterior do site não usa nenhuma função removida aqui.
-- Preserva dados: contas de acesso criadas (ibo_next.accounts) e a tabela ibo_next.registration_intents
-- permanecem. Nenhuma permissão é alterada por esta reversão.
begin;
select pg_catalog.pg_advisory_xact_lock(78260141);
drop trigger if exists ibo_ensure_account on auth.users;
drop function if exists public.ibo_registration_state();
drop function if exists public.ibo_set_registration_journey(text);
drop function if exists ibo_next.registration_state();
drop function if exists ibo_next.set_registration_journey(text);
drop function if exists ibo_next.ensure_my_account(uuid);
drop function if exists ibo_next.ensure_account_on_signup();
commit;
