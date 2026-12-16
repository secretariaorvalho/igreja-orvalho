-- Reversão de db/design-cell-requests.sql. Restaura políticas, funções e grants de células como estavam antes do Lote 4 etapa 2.
-- As tabelas ibo_next.cell_edit_requests e ibo_next.cell_deletions só são removidas se estiverem vazias.
-- Havendo pedidos ou exclusões registrados, elas são mantidas (sem acesso para authenticated) para preservar o histórico.
begin;
select pg_catalog.pg_advisory_xact_lock(78260142);

-- Políticas originais
drop policy if exists "celulas: le" on public.celulas;
drop policy if exists "celulas: apaga" on public.celulas;
drop policy if exists "celulas: cria" on public.celulas;
drop policy if exists "celulas: edita" on public.celulas;
grant insert,update,delete on public.celulas to authenticated;
create policy "celulas: apaga" on public.celulas for delete to authenticated
 using (( SELECT tem_permissao('cd'::text) AS tem_permissao));
create policy "celulas: cria" on public.celulas for insert to authenticated
 with check ((( SELECT tem_permissao('ce'::text) AS tem_permissao) AND ((NOT ( SELECT e_lider() AS e_lider)) OR ((lider_id = ( SELECT meu_membro_id() AS meu_membro_id)) OR (vice_lider_id = ( SELECT meu_membro_id() AS meu_membro_id))))));
create policy "celulas: edita" on public.celulas for update to authenticated
 using ((( SELECT tem_permissao('ce'::text) AS tem_permissao) AND ((NOT ( SELECT e_lider() AS e_lider)) OR (id IN ( SELECT minhas_celulas() AS minhas_celulas)))))
 with check ((( SELECT tem_permissao('ce'::text) AS tem_permissao) AND ((NOT ( SELECT e_lider() AS e_lider)) OR ((lider_id = ( SELECT meu_membro_id() AS meu_membro_id)) OR (vice_lider_id = ( SELECT meu_membro_id() AS meu_membro_id)) OR (id IN ( SELECT minhas_celulas() AS minhas_celulas))))));
create policy "celulas: le" on public.celulas for select to authenticated
 using (((( SELECT tem_permissao('cv'::text) AS tem_permissao) AND ((NOT ( SELECT e_lider() AS e_lider)) OR (id IN ( SELECT minhas_celulas() AS minhas_celulas)))) OR ( SELECT tem_permissao('mc'::text) AS tem_permissao) OR ( SELECT tem_permissao('me'::text) AS tem_permissao)));

-- Funções originais
create or replace function public.minhas_celulas() returns setof bigint
language sql stable security definer set search_path='' as $$
  select c.id from public.celulas c
  join ibo_next.member_links l on l.user_id = auth.uid()
  where (c.lider_id = l.member_id or c.vice_lider_id = l.member_id)
    and not exists (select 1 from ibo_next.password_flags f where f.user_id = auth.uid() and f.must_change)
  union
  select pf.celula_id from public.perfis pf
  where pf.user_id = auth.uid() and pf.papel = 'lider' and pf.celula_id is not null
    and not exists (select 1 from ibo_next.password_flags f where f.user_id = auth.uid() and f.must_change)
$$;

create or replace function ibo_next.celulas_overview() returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb;
begin
  if public.papel_atual() not in ('admin','secretaria','jornada','lider') and not public.tem_permissao('cv') then raise exception 'sem permissao'; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', c.id, 'nome', c.nome, 'endereco', c.endereco, 'dia', c.dia, 'horario', c.horario,
    'lider', (select jsonb_build_object('nome', m.nome) from public.membros m where m.id=c.lider_id),
    'vice', (select jsonb_build_object('nome', m.nome) from public.membros m where m.id=c.vice_lider_id),
    'anfitriao', (select jsonb_build_object('nome', m.nome) from public.membros m where m.id=c.anfitriao_id),
    'total', (select count(*) from public.membros m where m.celula_id=c.id and m.excluido_em is null)
  ) order by c.nome), '[]'::jsonb) into r
  from public.celulas c
  where public.tem_permissao('cv') and (not public.e_lider() or c.id in (select public.minhas_celulas()));
  return r;
end $$;

-- Remove as funções novas
drop function if exists public.ibo_submit_cell_request(bigint,jsonb);
drop function if exists public.ibo_decide_cell_request(bigint,text,text);
drop function if exists public.ibo_list_cell_requests();
drop function if exists public.ibo_admin_save_cell(bigint,jsonb,timestamptz);
drop function if exists public.ibo_cell_delete_preview(bigint);
drop function if exists public.ibo_admin_delete_cell(bigint,timestamptz);
drop function if exists ibo_next.submit_cell_request(bigint,jsonb);
drop function if exists ibo_next.decide_cell_request(bigint,text,text);
drop function if exists ibo_next.list_cell_requests();
drop function if exists ibo_next.admin_save_cell(bigint,jsonb,timestamptz);
drop function if exists ibo_next.cell_delete_preview(bigint);
drop function if exists ibo_next.admin_delete_cell(bigint,timestamptz);
drop function if exists ibo_next.cell_clean(jsonb,text[],boolean);
drop function if exists ibo_next.cell_snapshot(public.celulas);
drop function if exists ibo_next.cell_leads(uuid,bigint);
drop function if exists ibo_next.cell_gate(boolean);

-- Tabelas: sem DROP quando há histórico
do $$ begin
 if to_regclass('ibo_next.cell_edit_requests') is not null then
  if (select count(*) from ibo_next.cell_edit_requests)=0 then
   drop table ibo_next.cell_edit_requests;
  else
   revoke all on ibo_next.cell_edit_requests from public,anon,authenticated;
   raise notice 'cell_edit_requests mantida: há pedidos registrados';
  end if;
 end if;
 if to_regclass('ibo_next.cell_deletions') is not null then
  if (select count(*) from ibo_next.cell_deletions)=0 then
   drop table ibo_next.cell_deletions;
  else
   raise notice 'cell_deletions mantida: há exclusões registradas';
  end if;
 end if;
end $$;
commit;
