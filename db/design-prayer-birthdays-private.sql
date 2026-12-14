-- Candidate only. No exposure or production deployment.
begin;
create function ibo_next.prayer_eligible() returns table(member_id bigint,gender text)
language sql stable security definer set search_path='' as $$
 select m.id,m.genero from public.membros m join ibo_next.prayer_participants p on p.member_id=m.id
 where p.opted_in and m.situacao='Ativo' and m.excluido_em is null and m.genero in ('Masculino','Feminino')
$$;
create function ibo_next.publish_prayer(p_version bigint) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not ibo_next.can_use('prayer.manage') then raise exception 'Acesso negado'; end if;
 perform pg_catalog.pg_advisory_xact_lock(78260142);
 lock table ibo_next.prayer_links, ibo_next.prayer_participants, public.membros in share row exclusive mode;
 perform 1 from ibo_next.prayer_versions where id=p_version and status='draft' for update;
 if not found then raise exception 'Versão inválida'; end if;
 if exists(select 1 from ibo_next.prayer_links l left join ibo_next.prayer_eligible() a on a.member_id=l.from_member left join ibo_next.prayer_eligible() b on b.member_id=l.to_member where l.version_id=p_version and (a.member_id is null or b.member_id is null or a.gender<>b.gender)) then raise exception 'Vínculo inválido'; end if;
 if exists(select 1 from ibo_next.prayer_eligible() a where (select count(*) from ibo_next.prayer_eligible() b where b.gender=a.gender)>=2 and (not exists(select 1 from ibo_next.prayer_links l where l.version_id=p_version and l.from_member=a.member_id) or not exists(select 1 from ibo_next.prayer_links l where l.version_id=p_version and l.to_member=a.member_id))) then raise exception 'Distribuição incompleta'; end if;
 update ibo_next.prayer_versions set status='archived' where status='published';
 update ibo_next.prayer_versions set status='published',published_at=now(),published_by=auth.uid() where id=p_version;
 insert into ibo_next.notifications(recipient,event_key,kind)
 select a.user_id,'prayer:'||p_version,'prayer_changed' from ibo_next.member_links ml join ibo_next.accounts a on a.user_id=ml.user_id join ibo_next.prayer_eligible() e on e.member_id=ml.member_id where not a.blocked
 on conflict do nothing;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'prayer.publish',p_version::text);
end $$;
create function ibo_next.my_prayer() returns table(direction text,full_name text)
language sql stable security definer set search_path='' as $$
 with me as (select ml.member_id,e.gender from ibo_next.member_links ml join ibo_next.prayer_eligible() e on e.member_id=ml.member_id where ml.user_id=auth.uid() and ibo_next.actor_tier() is not null),
 links as (select l.* from ibo_next.prayer_links l join ibo_next.prayer_versions v on v.id=l.version_id and v.status='published')
 select 'outgoing'::text,m.nome from me join links l on l.from_member=me.member_id join ibo_next.prayer_eligible() e on e.member_id=l.to_member and e.gender=me.gender join public.membros m on m.id=e.member_id
 union all
 select 'incoming'::text,m.nome from me join links l on l.to_member=me.member_id join ibo_next.prayer_eligible() e on e.member_id=l.from_member and e.gender=me.gender join public.membros m on m.id=e.member_id
$$;
-- Member birthdays require explicit visibility consent, separate from original registration consent.
create table ibo_next.member_birthday_visibility(member_id bigint primary key references public.membros(id) on delete cascade, visible boolean not null default false);
alter table ibo_next.member_birthday_visibility enable row level security;
revoke all on ibo_next.member_birthday_visibility from public,anon,authenticated;
create function ibo_next.member_birthdays(p_month integer) returns table(full_name text,day integer,month integer)
language sql stable security definer set search_path='' as $$
 select m.nome,extract(day from m.data_nascimento)::int,extract(month from m.data_nascimento)::int
 from public.membros m join ibo_next.member_birthday_visibility v on v.member_id=m.id and v.visible
 where m.situacao='Ativo' and m.excluido_em is null and extract(month from m.data_nascimento)=p_month and exists(select 1 from ibo_next.my_member())
 order by 2,1
$$;
create function ibo_next.legend_birthdays(p_month integer) returns table(full_name text,day integer,month integer)
language sql stable security definer set search_path='' as $$
 select l.full_name,extract(day from l.birth_date)::int,extract(month from l.birth_date)::int
 from ibo_next.legend_members l where l.active and l.birthday_visible and extract(month from l.birth_date)=p_month and ibo_next.actor_tier() is not null and
 (exists(select 1 from ibo_next.legend_members me where me.user_id=auth.uid() and me.active and me.group_id=l.group_id) or exists(select 1 from ibo_next.legend_managers g where g.user_id=auth.uid() and g.group_id=l.group_id))
 order by 2,1
$$;
create function ibo_next.list_admin_requests() returns setof ibo_next.admin_requests
language sql stable security definer set search_path='' as $$
 select r.* from ibo_next.admin_requests r where ibo_next.actor_tier()='general' or (ibo_next.actor_tier()='admin' and r.requester=auth.uid()) order by r.created_at desc,r.id desc limit 100
$$;
revoke all on all functions in schema ibo_next from public,anon,authenticated;
commit;
