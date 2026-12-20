-- Treinamentos IBO. Private metadata and private Storage; public invoker RPC only.
create table ibo_next.training_lessons (
 id uuid primary key default gen_random_uuid(),
 department text not null references public.ministerios(nome) on update cascade on delete restrict check(department<>'Nenhum'),
 course text not null check(length(btrim(course)) between 1 and 120),
 module text not null check(length(btrim(module)) between 1 and 120),
 title text not null check(length(btrim(title)) between 1 and 160),
 position integer not null default 1 check(position between 1 and 999),
 body text not null default '' check(length(body)<=20000),
 video_url text check(length(video_url)<=1000 and video_url ~ '^https://(www[.])?(youtube[.]com/watch[?]v=[A-Za-z0-9_-]{11}|youtu[.]be/[A-Za-z0-9_-]{11})$'),
 file_name text check(length(file_name) between 1 and 200 and file_name !~ '[[:cntrl:]]' and file_name ~* '[.](pdf|doc|docx|ppt|pptx)$'),
 state text not null default 'draft' check(state in ('draft','published','archived')),
 revision integer not null default 0,
 created_by uuid not null references ibo_next.accounts(user_id),
 created_at timestamptz not null default now(),
 published_at timestamptz
);
create index training_lessons_department on ibo_next.training_lessons(department,state);
create table ibo_next.training_progress (
 lesson_id uuid references ibo_next.training_lessons(id) on delete cascade,
 user_id uuid references ibo_next.accounts(user_id) on delete cascade,
 completed_at timestamptz not null default now(),
 primary key(lesson_id,user_id)
);
alter table ibo_next.training_lessons enable row level security;
alter table ibo_next.training_progress enable row level security;
revoke all on ibo_next.training_lessons,ibo_next.training_progress from public,anon,authenticated;

create function ibo_next.training_manage(p_department text) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from public.ministerios d where d.nome=p_department and d.nome<>'Nenhum') and
 (coalesce(ibo_next.actor_tier() in ('admin','general'),false) or exists(select 1 from ibo_next.my_leadership_scopes() s where s.scope_type='dept' and s.scope_id=p_department and s.profile_code in ('lider_depto','vice_lider_depto')))
$$;
create function ibo_next.training_view(p_department text) returns boolean language sql stable security definer set search_path='' as $$
 select ibo_next.training_manage(p_department) or (auth.uid() is not null and ibo_next.actor_tier() is not null and ibo_next.notice_recipient(auth.uid(),'dept:'||p_department,null,false))
$$;
create function ibo_next.training_storage_allowed(p_name text,p_write boolean) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from ibo_next.training_lessons l where l.file_name is not null and l.id::text||'/material'=p_name and
 (case when p_write then l.state='draft' and ibo_next.training_manage(l.department)
 else ibo_next.training_manage(l.department) or (l.state='published' and ibo_next.training_view(l.department)) end))
$$;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('ibo-training','ibo-training',false,10485760,array['application/pdf','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-powerpoint','application/vnd.openxmlformats-officedocument.presentationml.presentation']);
create policy ibo_training_download on storage.objects for select to authenticated using(bucket_id='ibo-training' and ibo_next.training_storage_allowed(name,false));
create policy ibo_training_upload on storage.objects for insert to authenticated with check(bucket_id='ibo-training' and ibo_next.training_storage_allowed(name,true));
create policy ibo_training_delete_draft on storage.objects for delete to authenticated using(bucket_id='ibo-training' and ibo_next.training_storage_allowed(name,true));

create function ibo_next.training_departments() returns table(department text,can_manage boolean) language sql stable security definer set search_path='' as $$
 select d.nome,ibo_next.training_manage(d.nome) from public.ministerios d where d.nome<>'Nenhum' and ibo_next.training_view(d.nome) order by d.nome
$$;
create function ibo_next.training_list() returns table(id uuid,department text,course text,module text,title text,"position" integer,body text,video_url text,file_name text,has_file boolean,state text,revision integer,completed boolean,can_manage boolean) language sql stable security definer set search_path='' as $$
 select l.id,l.department,l.course,l.module,l.title,l.position,l.body,l.video_url,l.file_name,
 exists(select 1 from storage.objects o where o.bucket_id='ibo-training' and o.name=l.id::text||'/material'),
 l.state,l.revision,exists(select 1 from ibo_next.training_progress p where p.lesson_id=l.id and p.user_id=auth.uid()),ibo_next.training_manage(l.department)
 from ibo_next.training_lessons l where (l.state='published' and ibo_next.training_view(l.department)) or ibo_next.training_manage(l.department)
 order by l.department,l.course,l.module,l.position,l.title,l.id
$$;
create function ibo_next.training_save(p_id uuid,p_revision integer,p_department text,p_course text,p_module text,p_title text,p_position integer,p_body text,p_video text,p_file text) returns uuid language plpgsql security definer set search_path='' as $$
 declare l ibo_next.training_lessons%rowtype; v_id uuid;
 begin
 if not coalesce(ibo_next.training_manage(p_department),false) then raise exception 'Acesso negado'; end if;
 if p_id is null then
 insert into ibo_next.training_lessons(department,course,module,title,position,body,video_url,file_name,created_by)
 values(p_department,btrim(p_course),btrim(p_module),btrim(p_title),p_position,coalesce(p_body,''),nullif(p_video,''),nullif(p_file,''),auth.uid()) returning id into v_id;
 else
 select * into l from ibo_next.training_lessons where id=p_id for update;
 if not found or l.department is distinct from p_department or l.revision is distinct from p_revision or l.state='archived' then raise exception 'Aula indisponível ou alterada'; end if;
 if l.file_name is distinct from nullif(p_file,'') and (l.state<>'draft' or exists(select 1 from storage.objects o where o.bucket_id='ibo-training' and o.name=l.id::text||'/material')) then raise exception 'Arquivo já vinculado'; end if;
 update ibo_next.training_lessons set course=btrim(p_course),module=btrim(p_module),title=btrim(p_title),position=p_position,body=coalesce(p_body,''),video_url=nullif(p_video,''),file_name=nullif(p_file,''),revision=revision+1 where id=p_id; v_id:=p_id;
 end if;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'training.save',v_id::text);
 return v_id;
 end $$;
create function ibo_next.training_state(p_id uuid,p_revision integer,p_action text) returns boolean language plpgsql security definer set search_path='' as $$
 declare l ibo_next.training_lessons%rowtype;
 begin
 select * into l from ibo_next.training_lessons where id=p_id for update;
 if not found or not coalesce(ibo_next.training_manage(l.department),false) or l.revision is distinct from p_revision then raise exception 'Aula indisponível ou alterada'; end if;
 if p_action='publish' and l.state='draft' then
 if length(btrim(l.body))=0 and l.video_url is null and l.file_name is null then raise exception 'Insira material'; end if;
 if l.file_name is not null and not exists(select 1 from storage.objects o where o.bucket_id='ibo-training' and o.name=l.id::text||'/material') then raise exception 'Envie o arquivo antes de publicar'; end if;
 update ibo_next.training_lessons set state='published',published_at=now(),revision=revision+1 where id=p_id;
 insert into ibo_next.notifications(recipient,event_key,kind)
 select a.user_id,'training:'||p_id::text,'church_training' from ibo_next.accounts a where ibo_next.notice_recipient(a.user_id,'dept:'||l.department,null,false) on conflict do nothing;
 elsif p_action='archive' and l.state in ('draft','published') then
 update ibo_next.training_lessons set state='archived',revision=revision+1 where id=p_id;
 else raise exception 'Operação inválida'; end if;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'training.'||p_action,p_id::text);
 return true;
 end $$;
create function ibo_next.training_complete(p_id uuid,p_done boolean) returns boolean language plpgsql security definer set search_path='' as $$
 declare l ibo_next.training_lessons%rowtype;
 begin
 select * into l from ibo_next.training_lessons where id=p_id for share;
 if not found or l.state<>'published' or not coalesce(ibo_next.training_view(l.department),false) or p_done is null then raise exception 'Acesso negado'; end if;
 if p_done then insert into ibo_next.training_progress(lesson_id,user_id) values(p_id,auth.uid()) on conflict do nothing;
 else delete from ibo_next.training_progress where lesson_id=p_id and user_id=auth.uid(); end if; return true;
 end $$;
create function ibo_next.training_report(p_id uuid) returns table(member_id bigint,full_name text,completed_at timestamptz) language plpgsql stable security definer set search_path='' as $$
 declare l ibo_next.training_lessons%rowtype;
 begin
 select * into l from ibo_next.training_lessons where id=p_id;
 if not found or not coalesce(ibo_next.training_manage(l.department),false) then raise exception 'Acesso negado'; end if;
 return query select m.id,m.nome,p.completed_at from public.membros m
 left join ibo_next.member_links ml on ml.member_id=m.id
 left join ibo_next.training_progress p on p.user_id=ml.user_id and p.lesson_id=l.id
 where m.situacao='Ativo' and m.excluido_em is null and (m.ministerio=l.department or exists(select 1 from public.membro_ministerios mm where mm.membro_id=m.id and mm.ministerio=l.department)) order by m.nome,m.id;
 end $$;
alter table ibo_next.notifications drop constraint notifications_kind_check;
alter table ibo_next.notifications add constraint notifications_kind_check check(kind in ('admin_request','admin_decision','prayer_changed','church_news','church_event','legend_news','legend_event','personal','church_birthday','legend_birthday','church_devotional','legend_devotional','church_prayer_reminder','legend_prayer_reminder','church_training'));
create function public.ibo_training_departments() returns table(department text,can_manage boolean) language sql security invoker set search_path='' as $$ select * from ibo_next.training_departments() $$;
revoke all on function ibo_next.training_departments(),public.ibo_training_departments() from public,anon,authenticated;
grant execute on function ibo_next.training_departments(),public.ibo_training_departments() to authenticated;
create function public.ibo_training_list() returns table(id uuid,department text,course text,module text,title text,"position" integer,body text,video_url text,file_name text,has_file boolean,state text,revision integer,completed boolean,can_manage boolean) language sql security invoker set search_path='' as $$ select * from ibo_next.training_list() $$;
revoke all on function ibo_next.training_list(),public.ibo_training_list() from public,anon,authenticated;
grant execute on function ibo_next.training_list(),public.ibo_training_list() to authenticated;
create function public.ibo_training_save(p_id uuid,p_revision integer,p_department text,p_course text,p_module text,p_title text,p_position integer,p_body text,p_video text,p_file text) returns uuid language sql security invoker set search_path='' as $$ select * from ibo_next.training_save(p_id,p_revision,p_department,p_course,p_module,p_title,p_position,p_body,p_video,p_file) $$;
revoke all on function ibo_next.training_save(uuid,integer,text,text,text,text,integer,text,text,text),public.ibo_training_save(uuid,integer,text,text,text,text,integer,text,text,text) from public,anon,authenticated;
grant execute on function ibo_next.training_save(uuid,integer,text,text,text,text,integer,text,text,text),public.ibo_training_save(uuid,integer,text,text,text,text,integer,text,text,text) to authenticated;
create function public.ibo_training_state(p_id uuid,p_revision integer,p_action text) returns boolean language sql security invoker set search_path='' as $$ select * from ibo_next.training_state(p_id,p_revision,p_action) $$;
revoke all on function ibo_next.training_state(uuid,integer,text),public.ibo_training_state(uuid,integer,text) from public,anon,authenticated;
grant execute on function ibo_next.training_state(uuid,integer,text),public.ibo_training_state(uuid,integer,text) to authenticated;
create function public.ibo_training_complete(p_id uuid,p_done boolean) returns boolean language sql security invoker set search_path='' as $$ select * from ibo_next.training_complete(p_id,p_done) $$;
revoke all on function ibo_next.training_complete(uuid,boolean),public.ibo_training_complete(uuid,boolean) from public,anon,authenticated;
grant execute on function ibo_next.training_complete(uuid,boolean),public.ibo_training_complete(uuid,boolean) to authenticated;
create function public.ibo_training_report(p_id uuid) returns table(member_id bigint,full_name text,completed_at timestamptz) language sql security invoker set search_path='' as $$ select * from ibo_next.training_report(p_id) $$;
revoke all on function ibo_next.training_report(uuid),public.ibo_training_report(uuid) from public,anon,authenticated;
grant execute on function ibo_next.training_report(uuid),public.ibo_training_report(uuid) to authenticated;
revoke all on function ibo_next.training_manage(text),ibo_next.training_view(text),ibo_next.training_storage_allowed(text,boolean) from public,anon,authenticated;
grant execute on function ibo_next.training_storage_allowed(text,boolean) to authenticated;
