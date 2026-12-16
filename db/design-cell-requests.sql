-- Lote 4, etapa 2: células. Administração direta por Administrador Geral e Administrador (ibo_next.actor_tier()),
-- pedidos de criação e edição de líderes com aprovação administrativa, exclusão com aviso de impacto e cópia dos vínculos.
-- Não aplicar sem aprovação. Reversão: db/rollback-cell-requests.sql.
-- Dependências já existentes no banco: public.celulas, public.membros, public.perfis, ibo_next.accounts, ibo_next.member_links,
-- ibo_next.password_flags, ibo_next.audit, ibo_next.actor_tier(), public.tem_permissao(text), public.e_lider().
begin;
select pg_catalog.pg_advisory_xact_lock(78260142);

-- 1) Tabelas privadas (sem DROP em reversão se houver registros)
create table if not exists ibo_next.cell_edit_requests (
 id bigint generated always as identity primary key,
 kind text not null check (kind in ('create','edit')),
 cell_id bigint references public.celulas(id) on delete set null,
 cell_name_snapshot text,
 requester uuid not null references ibo_next.accounts(user_id) on delete restrict,
 requester_member bigint references public.membros(id) on delete set null,
 previous_data jsonb,
 proposed_data jsonb not null check (jsonb_typeof(proposed_data)='object'),
 base_updated_at timestamptz,
 status text not null default 'pendente' check (status in ('pendente','aprovado','rejeitado')),
 created_at timestamptz not null default now(),
 decided_by uuid references ibo_next.accounts(user_id) on delete restrict,
 decided_at timestamptz,
 rejection_reason text,
 result_cell_id bigint references public.celulas(id) on delete set null,
 check ((status='pendente' and decided_by is null and decided_at is null) or (status<>'pendente' and decided_by is not null and decided_at is not null)),
 check (status<>'rejeitado' or char_length(btrim(coalesce(rejection_reason,''))) between 3 and 500),
 check (status='rejeitado' or rejection_reason is null),
 check (kind='create' or cell_id is not null or cell_name_snapshot is not null)
);
create unique index if not exists cell_requests_one_pending_edit on ibo_next.cell_edit_requests(cell_id) where status='pendente' and kind='edit';
create unique index if not exists cell_requests_one_pending_create on ibo_next.cell_edit_requests(requester) where status='pendente' and kind='create';
create index if not exists cell_requests_requester_idx on ibo_next.cell_edit_requests(requester,created_at desc);

-- Cópia dos vínculos desfeitos por ON DELETE SET NULL (membros.celula_id e perfis.celula_id) e da própria célula.
-- Restauração manual: reinserir cell_data em public.celulas e refazer o vínculo com member_ids / profile_user_ids.
create table if not exists ibo_next.cell_deletions (
 id bigint generated always as identity primary key,
 cell_id bigint not null,
 cell_data jsonb not null,
 member_ids bigint[] not null default '{}',
 profile_user_ids uuid[] not null default '{}',
 deleted_by uuid not null references ibo_next.accounts(user_id) on delete restrict,
 deleted_at timestamptz not null default now()
);

alter table ibo_next.cell_edit_requests enable row level security;
alter table ibo_next.cell_deletions enable row level security;
revoke all on ibo_next.cell_edit_requests from public,anon,authenticated;
revoke all on ibo_next.cell_deletions from public,anon,authenticated;
grant select on ibo_next.cell_edit_requests to authenticated;
drop policy if exists cell_requests_select on ibo_next.cell_edit_requests;
create policy cell_requests_select on ibo_next.cell_edit_requests for select to authenticated
 using ((select ibo_next.actor_tier()) is not null
        and (requester=(select auth.uid()) or (select ibo_next.actor_tier()) in ('general','admin')));
revoke all on all sequences in schema ibo_next from public,anon,authenticated;

-- 2) Auxiliares internas (sem grant)
create or replace function ibo_next.cell_gate(p_admin boolean) returns uuid
language plpgsql stable security definer set search_path='' as $$
declare v_actor uuid:=auth.uid(); v_tier text:=ibo_next.actor_tier();
begin
 if v_actor is null or v_tier is null then raise exception 'Acesso negado'; end if;
 if exists(select 1 from ibo_next.password_flags f where f.user_id=v_actor and f.must_change) then raise exception 'Acesso negado'; end if;
 if p_admin and v_tier not in ('general','admin') then raise exception 'Acesso negado'; end if;
 return v_actor;
end $$;

create or replace function ibo_next.cell_leads(p_user uuid,p_cell bigint) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.celulas c join ibo_next.member_links l on l.user_id=p_user
  where c.id=p_cell and (c.lider_id=l.member_id or c.vice_lider_id=l.member_id))
$$;

create or replace function ibo_next.cell_snapshot(c public.celulas) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object('nome',c.nome,'endereco',c.endereco,'dia',c.dia,'horario',left(c.horario::text,5),
  'lider_id',c.lider_id,'vice_lider_id',c.vice_lider_id,'anfitriao_id',c.anfitriao_id)
$$;

-- Valida e normaliza os campos recebidos (rejeita qualquer campo fora de p_allowed).
create or replace function ibo_next.cell_clean(p_data jsonb,p_allowed text[],p_need_name boolean) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare k text; v jsonb; t text; mid bigint; res jsonb:='{}'::jsonb;
begin
 if p_data is null or jsonb_typeof(p_data)<>'object' then raise exception 'Dados inválidos'; end if;
 for k in select jsonb_object_keys(p_data) loop
  if not (k=any(p_allowed)) then raise exception 'Campo não permitido: %',k; end if;
  v:=p_data->k;
  if k in ('nome','endereco','dia','horario') then
   if jsonb_typeof(v)='null' then t:=null;
   elsif jsonb_typeof(v)<>'string' then raise exception 'Valor inválido: %',k;
   else t:=nullif(btrim(v#>>'{}'),''); end if;
   if k='nome' and (t is null or char_length(t) not between 2 and 120) then raise exception 'Nome inválido'; end if;
   if k='endereco' and char_length(coalesce(t,''))>200 then raise exception 'Endereço inválido'; end if;
   if k='dia' and t is not null and t<>all(array['Domingo','Segunda-feira','Terça-feira','Quarta-feira','Quinta-feira','Sexta-feira','Sábado']) then raise exception 'Dia inválido'; end if;
   if k='horario' and t is not null then
    if t !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9])?$' then raise exception 'Horário inválido'; end if;
    t:=left(t,5);
   end if;
   res:=res||jsonb_build_object(k,t);
  else
   if jsonb_typeof(v)='null' then mid:=null;
   elsif jsonb_typeof(v)<>'number' or (v#>>'{}')!~'^[0-9]{1,18}$' then raise exception 'Valor inválido: %',k;
   else mid:=(v#>>'{}')::bigint; end if;
   if mid is not null and not exists(select 1 from public.membros m where m.id=mid and m.excluido_em is null) then raise exception 'Membro inválido: %',k; end if;
   res:=res||jsonb_build_object(k,mid);
  end if;
 end loop;
 if p_need_name and not (res ? 'nome') then raise exception 'Nome inválido'; end if;
 if res ? 'lider_id' and res ? 'vice_lider_id' and jsonb_typeof(res->'lider_id')<>'null' and res->'lider_id'=res->'vice_lider_id' then
  raise exception 'Líder e vice-líder devem ser pessoas diferentes';
 end if;
 return res;
end $$;

-- 3) Pedido do líder ou vice-líder (p_cell nulo = pedido de criação)
create or replace function ibo_next.submit_cell_request(p_cell bigint,p_data jsonb) returns bigint
language plpgsql volatile security definer set search_path='' as $$
declare v_actor uuid:=ibo_next.cell_gate(false); v_member bigint; v_clean jsonb; v_prev jsonb; v_cell public.celulas%rowtype; v_id bigint;
begin
 if ibo_next.actor_tier() in ('general','admin') then raise exception 'Administradores alteram direto, sem pedido'; end if;
 select l.member_id into v_member from ibo_next.member_links l where l.user_id=v_actor;
 if v_member is null then raise exception 'Acesso negado'; end if;
 v_clean:=ibo_next.cell_clean(p_data,array['nome','endereco','dia','horario','anfitriao_id'],p_cell is null);
 begin
  if p_cell is null then
   if not exists(select 1 from public.celulas c where c.lider_id=v_member or c.vice_lider_id=v_member) then raise exception 'Acesso negado'; end if;
   insert into ibo_next.cell_edit_requests(kind,requester,requester_member,proposed_data)
   values('create',v_actor,v_member,v_clean) returning id into v_id;
  else
   select * into v_cell from public.celulas where id=p_cell for share;
   if not found then raise exception 'Célula não encontrada'; end if;
   if not ibo_next.cell_leads(v_actor,p_cell) then raise exception 'Acesso negado'; end if;
   v_prev:=ibo_next.cell_snapshot(v_cell);
   select coalesce(jsonb_object_agg(e.key,e.value),'{}'::jsonb) into v_clean from jsonb_each(v_clean) e where e.value is distinct from (v_prev->e.key);
   if v_clean='{}'::jsonb then raise exception 'Nenhuma alteração informada'; end if;
   insert into ibo_next.cell_edit_requests(kind,cell_id,cell_name_snapshot,requester,requester_member,previous_data,proposed_data,base_updated_at)
   values('edit',p_cell,v_cell.nome,v_actor,v_member,v_prev,v_clean,v_cell.atualizado_em) returning id into v_id;
  end if;
 exception when unique_violation then raise exception 'Já existe um pedido pendente';
 end;
 insert into ibo_next.audit(actor,action,subject) values(v_actor,'cell.request.submit','request:'||v_id||':cell:'||coalesce(p_cell::text,'new'));
 return v_id;
end $$;

-- 4) Decisão administrativa (aprovar aplica a mudança na mesma transação)
create or replace function ibo_next.decide_cell_request(p_id bigint,p_decision text,p_reason text) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare v_actor uuid:=ibo_next.cell_gate(true); r ibo_next.cell_edit_requests%rowtype; c public.celulas%rowtype;
 v_prop jsonb; v_member bigint; v_new bigint; why text:=nullif(btrim(coalesce(p_reason,'')),'');
begin
 if p_decision is null or p_decision not in ('approve','reject') then raise exception 'Decisão inválida'; end if;
 select * into r from ibo_next.cell_edit_requests where id=p_id for update;
 if not found then raise exception 'Pedido não encontrado'; end if;
 if r.status<>'pendente' then raise exception 'Pedido já decidido'; end if;
 if r.requester=v_actor then raise exception 'Acesso negado'; end if;
 if p_decision='reject' then
  if why is null or char_length(why) not between 3 and 500 then raise exception 'Motivo da rejeição obrigatório'; end if;
  update ibo_next.cell_edit_requests set status='rejeitado',decided_by=v_actor,decided_at=now(),rejection_reason=why where id=r.id;
  insert into ibo_next.audit(actor,action,subject) values(v_actor,'cell.request.reject','request:'||r.id||':cell:'||coalesce(r.cell_id::text,'new'));
  return jsonb_build_object('id',r.id,'status','rejeitado');
 end if;
 if r.kind='edit' then
  select * into c from public.celulas where id=r.cell_id for update;
  if not found then raise exception 'A célula não existe mais; rejeite o pedido'; end if;
  if c.atualizado_em is distinct from r.base_updated_at then raise exception 'A célula foi alterada depois do pedido; rejeite e peça um novo pedido'; end if;
  if not ibo_next.cell_leads(r.requester,r.cell_id) then raise exception 'O solicitante não lidera mais esta célula; rejeite o pedido'; end if;
  v_prop:=ibo_next.cell_clean(r.proposed_data,array['nome','endereco','dia','horario','anfitriao_id'],false);
  update public.celulas set
   nome=case when v_prop ? 'nome' then v_prop->>'nome' else nome end,
   endereco=case when v_prop ? 'endereco' then v_prop->>'endereco' else endereco end,
   dia=case when v_prop ? 'dia' then v_prop->>'dia' else dia end,
   horario=case when v_prop ? 'horario' then (v_prop->>'horario')::time else horario end,
   anfitriao_id=case when v_prop ? 'anfitriao_id' then (v_prop->>'anfitriao_id')::bigint else anfitriao_id end,
   atualizado_em=now()
  where id=c.id;
  v_new:=c.id;
 else
  select l.member_id into v_member from ibo_next.member_links l where l.user_id=r.requester;
  if v_member is null or not exists(select 1 from public.celulas x where x.lider_id=v_member or x.vice_lider_id=v_member) then
   raise exception 'O solicitante não lidera mais nenhuma célula; rejeite o pedido';
  end if;
  v_prop:=ibo_next.cell_clean(r.proposed_data,array['nome','endereco','dia','horario','anfitriao_id'],true);
  insert into public.celulas(nome,endereco,dia,horario,lider_id,anfitriao_id)
  values(v_prop->>'nome',v_prop->>'endereco',v_prop->>'dia',(v_prop->>'horario')::time,v_member,(v_prop->>'anfitriao_id')::bigint)
  returning id into v_new;
 end if;
 update ibo_next.cell_edit_requests set status='aprovado',decided_by=v_actor,decided_at=now(),result_cell_id=v_new where id=r.id;
 insert into ibo_next.audit(actor,action,subject) values(v_actor,'cell.request.approve','request:'||r.id||':cell:'||v_new);
 return jsonb_build_object('id',r.id,'status','aprovado','cell_id',v_new);
end $$;

create or replace function ibo_next.list_cell_requests() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_actor uuid:=ibo_next.cell_gate(false); v_admin boolean:=ibo_next.actor_tier() in ('general','admin');
begin
 return coalesce((
  select jsonb_agg(jsonb_build_object(
   'id',r.id,'tipo',r.kind,'cell_id',r.cell_id,'cell_nome',coalesce(c.nome,r.cell_name_snapshot,r.proposed_data->>'nome'),
   'status',r.status,'criado_em',r.created_at,'decidido_em',r.decided_at,'motivo_rejeicao',r.rejection_reason,
   'anterior',r.previous_data,'proposto',r.proposed_data,'celula_criada',r.result_cell_id,
   'solicitante',case when v_admin then (select m.nome from public.membros m where m.id=r.requester_member) end
  ) order by (r.status='pendente') desc,r.created_at desc,r.id desc)
  from (select q.* from ibo_next.cell_edit_requests q where v_admin or q.requester=v_actor
        order by (q.status='pendente') desc,q.created_at desc,q.id desc limit 200) r
  left join public.celulas c on c.id=r.cell_id),'[]'::jsonb);
end $$;

-- 5) Administração direta (p_id nulo = criar). Edição exige p_expected = atualizado_em lido pela tela.
create or replace function ibo_next.admin_save_cell(p_id bigint,p_data jsonb,p_expected timestamptz) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare v_actor uuid:=ibo_next.cell_gate(true); v_clean jsonb; c public.celulas%rowtype; v_prev jsonb; v_l bigint; v_v bigint;
begin
 v_clean:=ibo_next.cell_clean(p_data,array['nome','endereco','dia','horario','lider_id','vice_lider_id','anfitriao_id'],p_id is null);
 if p_id is null then
  insert into public.celulas(nome,endereco,dia,horario,lider_id,vice_lider_id,anfitriao_id)
  values(v_clean->>'nome',v_clean->>'endereco',v_clean->>'dia',(v_clean->>'horario')::time,
   (v_clean->>'lider_id')::bigint,(v_clean->>'vice_lider_id')::bigint,(v_clean->>'anfitriao_id')::bigint)
  returning * into c;
  insert into ibo_next.audit(actor,action,subject) values(v_actor,'cell.create','cell:'||c.id);
 else
  if p_expected is null then raise exception 'Informe a versão da célula'; end if;
  select * into c from public.celulas where id=p_id for update;
  if not found then raise exception 'Célula não encontrada'; end if;
  if c.atualizado_em is distinct from p_expected then raise exception 'A célula foi alterada por outra pessoa. Recarregue e tente de novo'; end if;
  v_l:=case when v_clean ? 'lider_id' then (v_clean->>'lider_id')::bigint else c.lider_id end;
  v_v:=case when v_clean ? 'vice_lider_id' then (v_clean->>'vice_lider_id')::bigint else c.vice_lider_id end;
  if v_l is not null and v_l=v_v then raise exception 'Líder e vice-líder devem ser pessoas diferentes'; end if;
  v_prev:=ibo_next.cell_snapshot(c);
  update public.celulas set
   nome=case when v_clean ? 'nome' then v_clean->>'nome' else nome end,
   endereco=case when v_clean ? 'endereco' then v_clean->>'endereco' else endereco end,
   dia=case when v_clean ? 'dia' then v_clean->>'dia' else dia end,
   horario=case when v_clean ? 'horario' then (v_clean->>'horario')::time else horario end,
   lider_id=v_l,vice_lider_id=v_v,
   anfitriao_id=case when v_clean ? 'anfitriao_id' then (v_clean->>'anfitriao_id')::bigint else anfitriao_id end,
   atualizado_em=now()
  where id=p_id returning * into c;
  insert into ibo_next.audit(actor,action,subject) values(v_actor,'cell.update','cell:'||c.id||':prev='||v_prev::text);
 end if;
 return jsonb_build_object('id',c.id,'atualizado_em',c.atualizado_em);
end $$;

-- 6) Exclusão: prévia do impacto e exclusão com conferência de linha apagada
create or replace function ibo_next.cell_delete_preview(p_id bigint) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare c public.celulas%rowtype;
begin
 perform ibo_next.cell_gate(true);
 select * into c from public.celulas where id=p_id;
 if not found then raise exception 'Célula não encontrada'; end if;
 return jsonb_build_object('id',c.id,'nome',c.nome,'atualizado_em',c.atualizado_em,
  'membros_ativos',(select count(*) from public.membros m where m.celula_id=c.id and m.excluido_em is null),
  'membros_total',(select count(*) from public.membros m where m.celula_id=c.id),
  'perfis',(select count(*) from public.perfis pf where pf.celula_id=c.id),
  'lider',(select m.nome from public.membros m where m.id=c.lider_id),
  'vice',(select m.nome from public.membros m where m.id=c.vice_lider_id),
  'anfitriao',(select m.nome from public.membros m where m.id=c.anfitriao_id),
  'pedidos_pendentes',(select count(*) from ibo_next.cell_edit_requests q where q.cell_id=c.id and q.status='pendente'));
end $$;

create or replace function ibo_next.admin_delete_cell(p_id bigint,p_expected timestamptz) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare v_actor uuid:=ibo_next.cell_gate(true); c public.celulas%rowtype; v_members bigint[]; v_profiles uuid[]; v_del bigint; n integer;
begin
 if p_expected is null then raise exception 'Informe a versão da célula'; end if;
 select * into c from public.celulas where id=p_id for update;
 if not found then raise exception 'Célula não encontrada'; end if;
 if c.atualizado_em is distinct from p_expected then raise exception 'A célula foi alterada por outra pessoa. Recarregue e tente de novo'; end if;
 select coalesce(array_agg(m.id order by m.id),'{}') into v_members from public.membros m where m.celula_id=p_id;
 select coalesce(array_agg(pf.user_id),'{}') into v_profiles from public.perfis pf where pf.celula_id=p_id;
 insert into ibo_next.cell_deletions(cell_id,cell_data,member_ids,profile_user_ids,deleted_by)
 values(p_id,to_jsonb(c),v_members,v_profiles,v_actor) returning id into v_del;
 update ibo_next.cell_edit_requests set status='rejeitado',decided_by=v_actor,decided_at=now(),rejection_reason='Célula excluída'
 where cell_id=p_id and status='pendente';
 delete from public.celulas where id=p_id;
 get diagnostics n=row_count;
 if n<>1 then raise exception 'A célula não foi excluída'; end if;
 insert into ibo_next.audit(actor,action,subject) values(v_actor,'cell.delete','cell:'||p_id||':deletion:'||v_del);
 return jsonb_build_object('id',p_id,'exclusao_id',v_del,'membros_desvinculados',cardinality(v_members),'perfis_desvinculados',cardinality(v_profiles));
end $$;

-- 7) Leitura revisada: minhas_celulas (bloqueio de conta), visão geral e política de leitura
create or replace function public.minhas_celulas() returns setof bigint
language sql stable security definer set search_path='' as $$
 select c.id from public.celulas c
 join ibo_next.member_links l on l.user_id=auth.uid()
 where (c.lider_id=l.member_id or c.vice_lider_id=l.member_id)
  and not exists(select 1 from ibo_next.password_flags f where f.user_id=auth.uid() and f.must_change)
  and not exists(select 1 from ibo_next.accounts a where a.user_id=auth.uid() and a.blocked)
 union
 select pf.celula_id from public.perfis pf
 where pf.user_id=auth.uid() and pf.papel='lider' and pf.celula_id is not null
  and not exists(select 1 from ibo_next.password_flags f where f.user_id=auth.uid() and f.must_change)
  and not exists(select 1 from ibo_next.accounts a where a.user_id=auth.uid() and a.blocked)
$$;

create or replace function ibo_next.celulas_overview() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_actor uuid:=auth.uid(); v_admin boolean:=coalesce(ibo_next.actor_tier() in ('general','admin'),false); r jsonb;
begin
 if v_actor is null then raise exception 'sem permissao'; end if;
 if not v_admin and not (public.tem_permissao('cv') or exists(select 1 from public.minhas_celulas())) then raise exception 'sem permissao'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
  'id',c.id,'nome',c.nome,'endereco',c.endereco,'dia',c.dia,'horario',c.horario,
  'lider_id',c.lider_id,'vice_lider_id',c.vice_lider_id,'anfitriao_id',c.anfitriao_id,'atualizado_em',c.atualizado_em,
  'lider',(select jsonb_build_object('nome',m.nome) from public.membros m where m.id=c.lider_id),
  'vice',(select jsonb_build_object('nome',m.nome) from public.membros m where m.id=c.vice_lider_id),
  'anfitriao',(select jsonb_build_object('nome',m.nome) from public.membros m where m.id=c.anfitriao_id),
  'total',(select count(*) from public.membros m where m.celula_id=c.id and m.excluido_em is null),
  'pode_solicitar',(not v_admin and ibo_next.cell_leads(v_actor,c.id)
    and not exists(select 1 from ibo_next.password_flags f where f.user_id=v_actor and f.must_change)),
  'pedido',(select jsonb_build_object('id',q.id,'status',q.status,'motivo_rejeicao',q.rejection_reason,'criado_em',q.created_at,'decidido_em',q.decided_at)
    from ibo_next.cell_edit_requests q where q.cell_id=c.id and q.requester=v_actor and q.kind='edit' order by q.id desc limit 1),
  'pedidos_pendentes',case when v_admin then (select count(*) from ibo_next.cell_edit_requests q where q.cell_id=c.id and q.status='pendente') end
 ) order by c.nome),'[]'::jsonb) into r
 from public.celulas c
 where v_admin or c.id in (select public.minhas_celulas()) or (public.tem_permissao('cv') and not public.e_lider());
 return r;
end $$;

create or replace function public.ibo_celulas_overview() returns jsonb
language sql set search_path='' as $$ select ibo_next.celulas_overview() $$;

-- 8) Wrappers públicos (invoker, mesmo padrão do projeto)
create or replace function public.ibo_submit_cell_request(p_cell bigint,p_data jsonb) returns bigint
language sql volatile security invoker set search_path='' as $$ select ibo_next.submit_cell_request(p_cell,p_data) $$;
create or replace function public.ibo_decide_cell_request(p_id bigint,p_decision text,p_reason text) returns jsonb
language sql volatile security invoker set search_path='' as $$ select ibo_next.decide_cell_request(p_id,p_decision,p_reason) $$;
create or replace function public.ibo_list_cell_requests() returns jsonb
language sql stable security invoker set search_path='' as $$ select ibo_next.list_cell_requests() $$;
create or replace function public.ibo_admin_save_cell(p_id bigint,p_data jsonb,p_expected timestamptz) returns jsonb
language sql volatile security invoker set search_path='' as $$ select ibo_next.admin_save_cell(p_id,p_data,p_expected) $$;
create or replace function public.ibo_cell_delete_preview(p_id bigint) returns jsonb
language sql stable security invoker set search_path='' as $$ select ibo_next.cell_delete_preview(p_id) $$;
create or replace function public.ibo_admin_delete_cell(p_id bigint,p_expected timestamptz) returns jsonb
language sql volatile security invoker set search_path='' as $$ select ibo_next.admin_delete_cell(p_id,p_expected) $$;

-- 9) Políticas de public.celulas: escrita só pelas RPCs; leitura preserva cv, mc e me e acrescenta a hierarquia real
alter table public.celulas enable row level security;
drop policy if exists "celulas: apaga" on public.celulas;
drop policy if exists "celulas: cria" on public.celulas;
drop policy if exists "celulas: edita" on public.celulas;
revoke insert,update,delete on public.celulas from anon,authenticated;
drop policy if exists "celulas: le" on public.celulas;
create policy "celulas: le" on public.celulas for select to authenticated using (
 (select ibo_next.actor_tier()) in ('general','admin')
 or id in (select public.minhas_celulas())
 or ((select public.tem_permissao('cv')) and not (select public.e_lider()))
 or (select public.tem_permissao('mc'))
 or (select public.tem_permissao('me'))
);

-- 10) Grants
revoke all on function
 ibo_next.cell_gate(boolean),ibo_next.cell_leads(uuid,bigint),ibo_next.cell_snapshot(public.celulas),ibo_next.cell_clean(jsonb,text[],boolean),
 ibo_next.submit_cell_request(bigint,jsonb),ibo_next.decide_cell_request(bigint,text,text),ibo_next.list_cell_requests(),
 ibo_next.admin_save_cell(bigint,jsonb,timestamptz),ibo_next.cell_delete_preview(bigint),ibo_next.admin_delete_cell(bigint,timestamptz),
 ibo_next.celulas_overview(),public.minhas_celulas(),public.ibo_celulas_overview(),
 public.ibo_submit_cell_request(bigint,jsonb),public.ibo_decide_cell_request(bigint,text,text),public.ibo_list_cell_requests(),
 public.ibo_admin_save_cell(bigint,jsonb,timestamptz),public.ibo_cell_delete_preview(bigint),public.ibo_admin_delete_cell(bigint,timestamptz)
 from public,anon,authenticated;
grant execute on function
 ibo_next.submit_cell_request(bigint,jsonb),ibo_next.decide_cell_request(bigint,text,text),ibo_next.list_cell_requests(),
 ibo_next.admin_save_cell(bigint,jsonb,timestamptz),ibo_next.cell_delete_preview(bigint),ibo_next.admin_delete_cell(bigint,timestamptz),
 ibo_next.celulas_overview(),public.minhas_celulas(),public.ibo_celulas_overview(),
 public.ibo_submit_cell_request(bigint,jsonb),public.ibo_decide_cell_request(bigint,text,text),public.ibo_list_cell_requests(),
 public.ibo_admin_save_cell(bigint,jsonb,timestamptz),public.ibo_cell_delete_preview(bigint),public.ibo_admin_delete_cell(bigint,timestamptz)
 to authenticated;
commit;
