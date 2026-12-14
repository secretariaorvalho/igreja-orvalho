-- Candidate schema, NOT applied. Isolated private schema, no API exposure.
-- No changes to existing tables, functions or roles. Review before deployment.
begin;
create schema ibo_next;
revoke all on schema ibo_next from public, anon, authenticated;
create table ibo_next.accounts (
 user_id uuid primary key references auth.users(id) on delete restrict,
 tier text not null default 'common' check(tier in ('common','admin','general')),
 blocked boolean not null default false,
 version bigint not null default 0
);
create table ibo_next.profiles (
 code text primary key, label text not null, reserved boolean not null default false
);
insert into ibo_next.profiles values
 ('administrador_geral','Administrador Geral',true),('administrador','Administrador',true),
 ('secretaria','Secretaria',false),('jornada','Jornada',false),('lider','Líder',false),
 ('membro','Membro',true),('legendario','Legendário',true),('gestor_legendarios','Gestor de Legendários',true);
create table ibo_next.profile_permissions (
 profile_code text references ibo_next.profiles(code) on delete cascade,
 permission text not null check(permission not in ('*','access.manage','access.privileged')),
 primary key(profile_code,permission)
);
insert into ibo_next.profile_permissions select papel,permissao from public.permissoes_acesso where papel in ('secretaria','jornada','lider');
create table ibo_next.assignments (
 user_id uuid references ibo_next.accounts(user_id) on delete restrict,
 profile_code text references ibo_next.profiles(code) on delete restrict,
 primary key(user_id,profile_code)
);
create table ibo_next.overrides (
 user_id uuid references ibo_next.accounts(user_id) on delete restrict,
 permission text check(permission not in ('*','access.manage','access.privileged')),
 decision text not null check(decision in ('allow','deny')), primary key(user_id,permission)
);
create table ibo_next.member_links (
 user_id uuid primary key references ibo_next.accounts(user_id) on delete restrict,
 member_id bigint unique not null references public.membros(id) on delete restrict,
 verified_at timestamptz not null, verified_by uuid not null references auth.users(id)
);
create table ibo_next.legend_groups(id bigint generated always as identity primary key,name text not null);
create table ibo_next.legend_members (
 id bigint generated always as identity primary key,
 user_id uuid unique references ibo_next.accounts(user_id) on delete restrict,
 group_id bigint not null references ibo_next.legend_groups(id),
 full_name text not null check(length(trim(full_name)) between 2 and 120),
 lgnd_number text not null unique check(length(trim(lgnd_number)) between 1 and 60),
 top text not null, top_date date not null, track text not null, city text not null,
 uf text, country text not null, birth_date date, birthday_visible boolean not null default false,
 active boolean not null default false
);
create table ibo_next.legend_managers (
 user_id uuid references ibo_next.accounts(user_id), group_id bigint references ibo_next.legend_groups(id),
 primary key(user_id,group_id)
);
create table ibo_next.served_tops (
 id bigint generated always as identity primary key,
 legend_id bigint not null references ibo_next.legend_members(id) on delete restrict,
 top text not null, top_date date not null, track text not null, city text not null, uf text, country text not null,
 unique nulls not distinct(legend_id,top,top_date,track,city,uf,country)
);
create table ibo_next.admin_requests (
 id bigint generated always as identity primary key,
 requester uuid not null references ibo_next.accounts(user_id),
 target uuid not null references ibo_next.accounts(user_id),
 action text not null check(action in ('appoint','revoke')),
 expected_version bigint not null, reason text not null check(length(trim(reason)) between 1 and 1000),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 created_at timestamptz not null default now(), decided_by uuid references ibo_next.accounts(user_id),
 decided_at timestamptz, decision_reason text,
 check(requester<>target),
 check((status='pending' and decided_by is null and decided_at is null and decision_reason is null) or
 (status<>'pending' and decided_by is not null and decided_at is not null and length(trim(decision_reason)) between 1 and 1000 and decision_reason is not null)),
 check(decided_by is null or (decided_by<>requester and decided_by<>target))
);
create unique index one_pending_admin_request on ibo_next.admin_requests(target) where status='pending';
create table ibo_next.prayer_participants (
 member_id bigint primary key references public.membros(id) on delete restrict,
 opted_in boolean not null default false
);
create table ibo_next.prayer_versions (
 id bigint generated always as identity primary key,
 status text not null default 'draft' check(status in ('draft','published','archived')),
 created_by uuid not null references ibo_next.accounts(user_id),
 created_at timestamptz not null default now(), published_at timestamptz,
 published_by uuid references ibo_next.accounts(user_id)
);
create unique index one_published_prayer on ibo_next.prayer_versions(status) where status='published';
create table ibo_next.prayer_links (
 version_id bigint references ibo_next.prayer_versions(id) on delete restrict,
 from_member bigint references ibo_next.prayer_participants(member_id),
 to_member bigint not null references ibo_next.prayer_participants(member_id),
 primary key(version_id,from_member), unique(version_id,to_member), check(from_member<>to_member)
);
create table ibo_next.notifications (
 id bigint generated always as identity primary key,
 recipient uuid not null references ibo_next.accounts(user_id),
 event_key text not null, kind text not null check(kind in ('admin_request','admin_decision','prayer_changed','church_news','church_event','legend_news','legend_event','personal')),
 created_at timestamptz not null default now(), read_at timestamptz,
 unique(recipient,event_key,kind)
);
create table ibo_next.audit (
 id bigint generated always as identity primary key, actor uuid references ibo_next.accounts(user_id),
 action text not null, subject text not null, created_at timestamptz not null default now()
);
do $$ declare t record; begin
 for t in select tablename from pg_tables where schemaname='ibo_next' loop
 execute format('alter table ibo_next.%I enable row level security',t.tablename);
 execute format('revoke all on table ibo_next.%I from public, anon, authenticated',t.tablename);
 end loop;
end $$;
revoke all on all sequences in schema ibo_next from public, anon, authenticated;
-- No accounts seeded, no privileges activated, no public API.
commit;
