-- Synthetic PostgreSQL fixture for CI only. Never execute against production.
create role anon nologin;
create role authenticated nologin;
create schema auth;
grant usage on schema auth to anon,authenticated;
create table auth.users(id uuid primary key);
create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id));
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;
create table public.celulas(id bigint primary key,nome text);
create table public.membros(id bigint primary key,nome text,data_nascimento date,telefone text,email text,celula_id bigint,ministerio text,situacao text,excluido_em timestamptz,genero text,estado_civil text,data_cadastro date);
create table public.ministerios(nome text not null,criado_em timestamptz not null default now(),lider_id bigint,vice_lider_id bigint);
create table public.permissoes_acesso(papel text,permissao text);
insert into public.permissoes_acesso values('secretaria','mv');

create role service_role nologin;
create table public.perfis(user_id uuid primary key references auth.users(id),papel text not null default 'pendente');

create function public.codigos_permissao() returns text[] language sql immutable as $$ select array['mv','me','mc','cv']::text[] $$;
