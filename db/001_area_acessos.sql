-- PROPOSTA: executar primeiro em banco de homologação, nunca automaticamente em produção.
begin;
create table public.ibo_area_acessos (
  user_id uuid not null references auth.users(id) on delete cascade,
  area text not null check (area in ('membro','legendario','gestor_legendario')),
  concedido_em timestamptz not null default now(),
  primary key (user_id, area)
);
alter table public.ibo_area_acessos enable row level security;
revoke all on public.ibo_area_acessos from public, anon, authenticated;
grant select on public.ibo_area_acessos to authenticated;
create policy ibo_area_proprio on public.ibo_area_acessos
  for select to authenticated using (user_id = (select auth.uid()));
-- Sem políticas de escrita para usuários autenticados. Concessão/revogação
-- somente por operador privilegiado até implementação e auditoria de uma RPC administrativa.
-- Não alterar perfis, permissões, políticas ou funções do sistema existente.
commit;
