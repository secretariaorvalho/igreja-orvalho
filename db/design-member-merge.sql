-- Mesclar cadastros duplicados de membros.
-- Quem pode: Administrador Geral, Administrador, ou Secretaria/Jornada com permissões Editar (me) e Apagar (md).
-- O cadastro duplicado NÃO é apagado: vai para a lixeira (excluido_em) com observação, e um snapshot fica em ibo_next.member_merges.
-- Todas as referências ao duplicado (chaves estrangeiras para public.membros) passam para o cadastro principal, na mesma transação.
-- Se houver conflito (ex.: os dois têm conta vinculada), nada é alterado e a função devolve erro.
-- Desfazer automático NÃO existe: o snapshot e a contagem de referências movidas servem para correção manual.
-- Não aplicar sem aprovação. Reversão: db/rollback-member-merge.sql.
begin;
select pg_catalog.pg_advisory_xact_lock(78260143);

create table if not exists ibo_next.member_merges (
 id bigint generated always as identity primary key,
 principal_id bigint not null,
 duplicate_id bigint not null,
 merged_by uuid not null,
 merged_at timestamptz not null default now(),
 filled jsonb not null default '[]'::jsonb,
 moved jsonb not null default '{}'::jsonb,
 duplicate_snapshot jsonb not null
);
alter table ibo_next.member_merges enable row level security;
revoke all on ibo_next.member_merges from public,anon,authenticated;
revoke all on all sequences in schema ibo_next from public,anon,authenticated;

create or replace function ibo_next.member_merge_can() returns boolean language sql stable security definer set search_path='' as $$
 select coalesce(ibo_next.actor_tier() in ('general','admin'),false)
 or (ibo_next.actor_tier() is not null
  and exists(select 1 from ibo_next.assignments a where a.user_id=auth.uid() and a.profile_code in ('secretaria','jornada'))
  and ibo_next.can_use('me') and ibo_next.can_use('md'))
$$;

-- Sugestões: mesmo nome (sem diferenciar maiúsculas) e mesma data de nascimento, ambos ativos na lista.
create or replace function ibo_next.member_merge_suggestions() returns table(id_a bigint,id_b bigint,nome text,data_nascimento date)
language plpgsql stable security definer set search_path='' as $$
begin
 if not ibo_next.member_merge_can() then raise exception 'Acesso negado'; end if;
 return query select a.id,b.id,a.nome,a.data_nascimento from public.membros a join public.membros b
  on a.id<b.id and lower(btrim(a.nome))=lower(btrim(b.nome)) and a.data_nascimento is not distinct from b.data_nascimento
  where a.excluido_em is null and b.excluido_em is null order by a.nome limit 100;
end $$;

create or replace function ibo_next.member_merge_search(p_q text) returns table(id bigint,nome text,data_nascimento date,telefone text,email text,situacao text,vinculado boolean)
language plpgsql stable security definer set search_path='' as $$
declare q text:=btrim(coalesce(p_q,''));
begin
 if not ibo_next.member_merge_can() then raise exception 'Acesso negado'; end if;
 if length(q)<3 or length(q)>80 then raise exception 'Digite de 3 a 80 letras'; end if;
 return query select m.id,m.nome,m.data_nascimento,m.telefone,m.email,m.situacao,exists(select 1 from ibo_next.member_links l where l.member_id=m.id)
  from public.membros m where m.excluido_em is null and m.nome ilike '%'||replace(replace(replace(q,'\','\\'),'%','\%'),'_','\_')||'%' order by m.nome limit 20;
end $$;

create or replace function ibo_next.member_merge_fill_columns() returns text[] language sql immutable set search_path='' as $$
 select array['telefone','email','data_nascimento','celula_id','discipulador_id','ministerio']
$$;

-- Prévia: dados dos dois, campos que seriam completados e quantas referências seriam movidas por tabela.
create or replace function ibo_next.member_merge_preview(p_principal bigint,p_duplicate bigint) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare p public.membros%rowtype;d public.membros%rowtype;pj jsonb;dj jsonb;col text;fill jsonb:='[]'::jsonb;moved jsonb:='{}'::jsonb;r record;n bigint;lp boolean;ld boolean;
begin
 if not ibo_next.member_merge_can() then raise exception 'Acesso negado'; end if;
 if p_principal is null or p_duplicate is null or p_principal=p_duplicate then raise exception 'Escolha dois cadastros diferentes'; end if;
 select * into p from public.membros where id=p_principal and excluido_em is null;if not found then raise exception 'Cadastro principal indisponível'; end if;
 select * into d from public.membros where id=p_duplicate and excluido_em is null;if not found then raise exception 'Cadastro duplicado indisponível'; end if;
 pj:=to_jsonb(p);dj:=to_jsonb(d);
 foreach col in array ibo_next.member_merge_fill_columns() loop
  if (pj->>col is null or btrim(pj->>col)='') and dj->>col is not null and btrim(dj->>col)<>'' then fill:=fill||to_jsonb(col); end if;
 end loop;
 for r in select c.conrelid::regclass::text tbl,a.attname::text col from pg_constraint c join pg_attribute a on a.attrelid=c.conrelid and a.attnum=c.conkey[1]
  where c.contype='f' and c.confrelid='public.membros'::regclass and array_length(c.conkey,1)=1 and c.conrelid<>'ibo_next.member_merges'::regclass order by 1,2 loop
  execute format('select count(*) from %s where %I=$1',r.tbl,r.col) into n using p_duplicate;
  if n>0 then moved:=moved||jsonb_build_object(r.tbl||'.'||r.col,n); end if;
 end loop;
 lp:=exists(select 1 from ibo_next.member_links where member_id=p_principal);ld:=exists(select 1 from ibo_next.member_links where member_id=p_duplicate);
 return jsonb_build_object('principal',jsonb_build_object('id',p.id,'nome',p.nome,'data_nascimento',p.data_nascimento,'telefone',p.telefone,'email',p.email,'vinculado',lp),
  'duplicate',jsonb_build_object('id',d.id,'nome',d.nome,'data_nascimento',d.data_nascimento,'telefone',d.telefone,'email',d.email,'vinculado',ld),
  'fill',fill,'moved',moved,'blocked',case when lp and ld then 'Os dois cadastros têm conta vinculada. Resolva o vínculo antes de mesclar.' else null end);
end $$;

create or replace function ibo_next.member_merge(p_principal bigint,p_duplicate bigint,p_confirm text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.membros%rowtype;d public.membros%rowtype;pj jsonb;dj jsonb;col text;fill jsonb:='[]'::jsonb;moved jsonb:='{}'::jsonb;r record;n bigint;mid bigint;
begin
 if auth.uid() is null or not ibo_next.member_merge_can() then raise exception 'Acesso negado'; end if;
 if p_confirm is distinct from 'MESCLAR' then raise exception 'Confirmação inválida'; end if;
 if p_principal is null or p_duplicate is null or p_principal=p_duplicate then raise exception 'Escolha dois cadastros diferentes'; end if;
 perform pg_advisory_xact_lock(78260143);
 select * into p from public.membros where id=least(p_principal,p_duplicate) for update;
 select * into d from public.membros where id=greatest(p_principal,p_duplicate) for update;
 select * into p from public.membros where id=p_principal and excluido_em is null;if not found then raise exception 'Cadastro principal indisponível'; end if;
 select * into d from public.membros where id=p_duplicate and excluido_em is null;if not found then raise exception 'Cadastro duplicado indisponível'; end if;
 if exists(select 1 from ibo_next.member_links where member_id=p_principal) and exists(select 1 from ibo_next.member_links where member_id=p_duplicate) then
  raise exception 'Os dois cadastros têm conta vinculada. Resolva o vínculo antes de mesclar.';
 end if;
 pj:=to_jsonb(p);dj:=to_jsonb(d);
 -- 1) Referências ao duplicado passam para o principal (qualquer chave estrangeira simples para public.membros).
 for r in select c.conrelid::regclass::text tbl,a.attname::text col from pg_constraint c join pg_attribute a on a.attrelid=c.conrelid and a.attnum=c.conkey[1]
  where c.contype='f' and c.confrelid='public.membros'::regclass and array_length(c.conkey,1)=1 and c.conrelid<>'ibo_next.member_merges'::regclass order by 1,2 loop
  begin
   execute format('update %s set %I=$1 where %I=$2',r.tbl,r.col,r.col) using p_principal,p_duplicate;
   get diagnostics n=row_count;
   if n>0 then moved:=moved||jsonb_build_object(r.tbl||'.'||r.col,n); end if;
  exception when unique_violation then
   raise exception 'Conflito em %: o cadastro principal já tem registro equivalente. Resolva manualmente antes de mesclar.',r.tbl;
  end;
 end loop;
 -- 2) Completa apenas campos vazios do principal com os do duplicado (nunca sobrescreve).
 foreach col in array ibo_next.member_merge_fill_columns() loop
  if (pj->>col is null or btrim(pj->>col)='') and dj->>col is not null and btrim(dj->>col)<>'' then
   if col='discipulador_id' and (dj->>col)::bigint in (p_principal,p_duplicate) then continue; end if;
   execute format('update public.membros set %I=(select %I from public.membros where id=$2) where id=$1',col,col) using p_principal,p_duplicate;
   fill:=fill||to_jsonb(col);
  end if;
 end loop;
 -- 3) Duplicado vai para a lixeira com observação (não é apagado).
 update public.membros set excluido_em=now(),
  observacoes=concat_ws(E'\n',nullif(btrim(observacoes),''),'Mesclado no cadastro #'||p_principal||' em '||to_char(now() at time zone 'America/Sao_Paulo','DD/MM/YYYY HH24:MI'))
  where id=p_duplicate;
 insert into ibo_next.member_merges(principal_id,duplicate_id,merged_by,filled,moved,duplicate_snapshot) values(p_principal,p_duplicate,auth.uid(),fill,moved,dj) returning id into mid;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'member.merge',p_duplicate::text||'->'||p_principal::text);
 return jsonb_build_object('merge_id',mid,'filled',fill,'moved',moved);
end $$;

create or replace function ibo_next.member_merge_history() returns table(id bigint,principal_id bigint,principal_nome text,duplicate_id bigint,duplicate_nome text,merged_at timestamptz,filled jsonb,moved jsonb)
language plpgsql stable security definer set search_path='' as $$
begin
 if not ibo_next.member_merge_can() then raise exception 'Acesso negado'; end if;
 return query select h.id,h.principal_id,(select m.nome from public.membros m where m.id=h.principal_id),h.duplicate_id,h.duplicate_snapshot->>'nome',h.merged_at,h.filled,h.moved
  from ibo_next.member_merges h order by h.id desc limit 50;
end $$;

-- Funções públicas (invoker) sobre as privadas
create or replace function public.ibo_member_merge_can() returns boolean language sql stable security invoker set search_path='' as $$ select ibo_next.member_merge_can() $$;
create or replace function public.ibo_member_merge_suggestions() returns table(id_a bigint,id_b bigint,nome text,data_nascimento date) language sql stable security invoker set search_path='' as $$ select * from ibo_next.member_merge_suggestions() $$;
create or replace function public.ibo_member_merge_search(p_q text) returns table(id bigint,nome text,data_nascimento date,telefone text,email text,situacao text,vinculado boolean) language sql stable security invoker set search_path='' as $$ select * from ibo_next.member_merge_search(p_q) $$;
create or replace function public.ibo_member_merge_preview(p_principal bigint,p_duplicate bigint) returns jsonb language sql stable security invoker set search_path='' as $$ select ibo_next.member_merge_preview(p_principal,p_duplicate) $$;
create or replace function public.ibo_member_merge(p_principal bigint,p_duplicate bigint,p_confirm text) returns jsonb language sql security invoker set search_path='' as $$ select ibo_next.member_merge(p_principal,p_duplicate,p_confirm) $$;
create or replace function public.ibo_member_merge_history() returns table(id bigint,principal_id bigint,principal_nome text,duplicate_id bigint,duplicate_nome text,merged_at timestamptz,filled jsonb,moved jsonb) language sql stable security invoker set search_path='' as $$ select * from ibo_next.member_merge_history() $$;

-- Permissões: internas só para authenticated (via wrappers), nada para anon/public. member_merge_fill_columns é interna.
revoke all on function ibo_next.member_merge_can(),ibo_next.member_merge_suggestions(),ibo_next.member_merge_search(text),ibo_next.member_merge_preview(bigint,bigint),ibo_next.member_merge(bigint,bigint,text),ibo_next.member_merge_history(),ibo_next.member_merge_fill_columns() from public,anon,authenticated;
grant execute on function ibo_next.member_merge_can(),ibo_next.member_merge_suggestions(),ibo_next.member_merge_search(text),ibo_next.member_merge_preview(bigint,bigint),ibo_next.member_merge(bigint,bigint,text),ibo_next.member_merge_history() to authenticated;
revoke all on function public.ibo_member_merge_can(),public.ibo_member_merge_suggestions(),public.ibo_member_merge_search(text),public.ibo_member_merge_preview(bigint,bigint),public.ibo_member_merge(bigint,bigint,text),public.ibo_member_merge_history() from public,anon,authenticated;
grant execute on function public.ibo_member_merge_can(),public.ibo_member_merge_suggestions(),public.ibo_member_merge_search(text),public.ibo_member_merge_preview(bigint,bigint),public.ibo_member_merge(bigint,bigint,text),public.ibo_member_merge_history() to authenticated;
commit;
