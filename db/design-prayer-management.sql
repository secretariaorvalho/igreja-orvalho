begin;
create function ibo_next.prayer_management_snapshot() returns jsonb language plpgsql stable security definer set search_path='' as $fn$
declare v bigint;
begin
 if not ibo_next.can_use('prayer.manage') then raise exception 'Acesso negado'; end if;
 select id into v from ibo_next.prayer_versions where status='published';
 return jsonb_build_object('published_version',v,'people',coalesce((select jsonb_agg(jsonb_build_object('id',e.member_id::text,'gender',e.gender,'name',m.nome) order by e.member_id) from ibo_next.prayer_eligible() e join public.membros m on m.id=e.member_id),'[]'::jsonb),'links',coalesce((select jsonb_agg(jsonb_build_object('from',l.from_member::text,'to',l.to_member::text)) from ibo_next.prayer_links l where l.version_id=v),'[]'::jsonb));
end $fn$;
create function ibo_next.save_prayer_draft(p_base bigint,p_links jsonb) returns bigint language plpgsql security definer set search_path='' as $fn$
declare v bigint; current_v bigint;
begin
 if not ibo_next.can_use('prayer.manage') then raise exception 'Acesso negado'; end if;
 perform pg_advisory_xact_lock(78260142);
 lock table ibo_next.prayer_links,ibo_next.prayer_participants,public.membros in share row exclusive mode;
 select id into current_v from ibo_next.prayer_versions where status='published';
 if current_v is distinct from p_base then raise exception 'Rede alterada; atualize a consulta'; end if;
 if p_links is null or jsonb_typeof(p_links)<>'array' then raise exception 'Distribuição inválida'; end if;
 if jsonb_array_length(p_links)>(select count(*) from ibo_next.prayer_eligible()) then raise exception 'Distribuição inválida'; end if;
 insert into ibo_next.prayer_versions(created_by) values(auth.uid()) returning id into v;
 insert into ibo_next.prayer_links(version_id,from_member,to_member) select v,(x->>'from')::bigint,(x->>'to')::bigint from jsonb_array_elements(p_links) x;
 if exists(select 1 from ibo_next.prayer_links l left join ibo_next.prayer_eligible() a on a.member_id=l.from_member left join ibo_next.prayer_eligible() b on b.member_id=l.to_member where l.version_id=v and (a.member_id is null or b.member_id is null or a.gender<>b.gender)) then raise exception 'Vínculo inválido'; end if;
 if exists(select 1 from ibo_next.prayer_eligible() a where (select count(*) from ibo_next.prayer_eligible() b where b.gender=a.gender)>=2 and (not exists(select 1 from ibo_next.prayer_links l where l.version_id=v and l.from_member=a.member_id) or not exists(select 1 from ibo_next.prayer_links l where l.version_id=v and l.to_member=a.member_id))) then raise exception 'Distribuição incompleta'; end if;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'prayer.draft',v::text);
 return v;
end $fn$;
create function ibo_next.confirm_prayer_draft(p_version bigint,p_base bigint) returns boolean language plpgsql security definer set search_path='' as $fn$
declare current_v bigint;
begin
 if not ibo_next.can_use('prayer.manage') then raise exception 'Acesso negado'; end if;
 perform pg_advisory_xact_lock(78260142);
 select id into current_v from ibo_next.prayer_versions where status='published';
 if current_v is distinct from p_base then raise exception 'Rede alterada; atualize a consulta'; end if;
 if not exists(select 1 from ibo_next.prayer_versions where id=p_version and status='draft' and created_by=auth.uid()) then raise exception 'Rascunho indisponível'; end if;
 perform ibo_next.publish_prayer(p_version);
 return true;
end $fn$;
create function public.ibo_prayer_management_snapshot() returns jsonb language sql stable security invoker set search_path='' as $fn$ select ibo_next.prayer_management_snapshot() $fn$;
create function public.ibo_save_prayer_draft(p_base bigint,p_links jsonb) returns bigint language sql security invoker set search_path='' as $fn$ select ibo_next.save_prayer_draft(p_base,p_links) $fn$;
create function public.ibo_confirm_prayer_draft(p_version bigint,p_base bigint) returns boolean language sql security invoker set search_path='' as $fn$ select ibo_next.confirm_prayer_draft(p_version,p_base) $fn$;
revoke all on function ibo_next.prayer_management_snapshot(),ibo_next.save_prayer_draft(bigint,jsonb),ibo_next.confirm_prayer_draft(bigint,bigint),public.ibo_prayer_management_snapshot(),public.ibo_save_prayer_draft(bigint,jsonb),public.ibo_confirm_prayer_draft(bigint,bigint) from public,anon,authenticated;
grant execute on function ibo_next.prayer_management_snapshot(),ibo_next.save_prayer_draft(bigint,jsonb),ibo_next.confirm_prayer_draft(bigint,bigint),public.ibo_prayer_management_snapshot(),public.ibo_save_prayer_draft(bigint,jsonb),public.ibo_confirm_prayer_draft(bigint,bigint) to authenticated;
commit;
