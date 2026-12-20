
create schema auth; create schema ibo_next;
create role anon; create role authenticated;
grant usage on schema ibo_next,auth to authenticated;
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
create table public.membros(id bigint primary key,nome text,situacao text,excluido_em timestamptz,ministerio text);
create table public.ministerios(nome text primary key,lider_id bigint,vice_lider_id bigint);
create table public.membro_ministerios(membro_id bigint,ministerio text);
create table ibo_next.accounts(user_id uuid primary key,tier text,blocked boolean not null default false);
create table ibo_next.assignments(user_id uuid,profile_code text);
create table ibo_next.member_links(user_id uuid primary key,member_id bigint);
create table ibo_next.audit(actor uuid,action text,subject text);
create table ibo_next.notifications(recipient uuid,event_key text,kind text check(kind in ('personal','church_training')),unique(recipient,event_key,kind));
create table ibo_next.content_items(id bigint primary key,kind text,audience text,state text,starts_at timestamptz,ends_at timestamptz,title text,worship_type_id bigint,worship_series_id bigint,worship_origin text);
create function ibo_next.actor_tier() returns text language sql stable as $$select tier from ibo_next.accounts where user_id=auth.uid() and not blocked$$;
create function ibo_next.training_manage(p_department text) returns boolean language sql stable as $$select coalesce(ibo_next.actor_tier() in ('admin','general'),false) or exists(select 1 from ibo_next.assignments where user_id=auth.uid() and profile_code='jornada')$$;
insert into public.ministerios values('Mídia',null,null),('Louvor',null,null),('Nenhum',null,null);
insert into public.membros values(1,'Ana','Ativo',null,'Mídia'),(2,'Beto','Ativo',null,'Mídia'),(3,'Caio','Ativo',null,'Louvor'),(4,'Dani','Ativo',null,'Mídia');
insert into ibo_next.accounts values('00000000-0000-0000-0000-000000000001','common',false),('00000000-0000-0000-0000-000000000002','common',false),('00000000-0000-0000-0000-000000000003','common',false),('00000000-0000-0000-0000-000000000004','common',false),('00000000-0000-0000-0000-000000000099','general',false);
insert into ibo_next.member_links values('00000000-0000-0000-0000-000000000001',1),('00000000-0000-0000-0000-000000000002',2),('00000000-0000-0000-0000-000000000003',3),('00000000-0000-0000-0000-000000000004',4);
insert into ibo_next.content_items values
 (11,'event','church','published',now()+interval '2 days',null,'Culto 1',1,null,null),
 (12,'event','church','published',now()+interval '4 days',null,'Culto 2',2,null,null),
 (13,'event','church','published',now()+interval '8 days',null,'Culto 3',1,null,null);
