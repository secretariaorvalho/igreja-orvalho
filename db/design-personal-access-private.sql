-- Candidate only; private schema; no API grants.
begin;
create function ibo_next.can_use(p_permission text) returns boolean
language sql stable security definer set search_path='' as $$
 select coalesce((
 select case
 when p_permission is null or p_permission in ('*','access.manage','access.privileged') then false
 when exists(select 1 from ibo_next.overrides o where o.user_id=a.user_id and o.permission=p_permission and o.decision='deny') then false
 when a.tier in ('admin','general') then true
 when exists(select 1 from ibo_next.overrides o where o.user_id=a.user_id and o.permission=p_permission and o.decision='allow') then true
 else exists(select 1 from ibo_next.assignments x join ibo_next.profile_permissions pp on pp.profile_code=x.profile_code where x.user_id=a.user_id and pp.permission=p_permission)
 end from ibo_next.accounts a where a.user_id=auth.uid() and ibo_next.actor_tier() is not null
 ),false)
$$;
create function ibo_next.my_member() returns table(member_id bigint,full_name text,birth_date date,phone text,email text,cell_name text,ministry text)
language sql stable security definer set search_path='' as $$
 select m.id,m.nome,m.data_nascimento,m.telefone,m.email,c.nome,m.ministerio
 from ibo_next.member_links l join public.membros m on m.id=l.member_id
 left join public.celulas c on c.id=m.celula_id
 where l.user_id=auth.uid() and ibo_next.actor_tier() is not null and m.situacao='Ativo' and m.excluido_em is null
$$;
create function ibo_next.my_legend() returns table(legend_id bigint,full_name text,lgnd_number text,top text,top_date date,track text,city text,uf text,country text)
language sql stable security definer set search_path='' as $$
 select l.id,l.full_name,l.lgnd_number,l.top,l.top_date,l.track,l.city,l.uf,l.country
 from ibo_next.legend_members l where l.user_id=auth.uid() and l.active and ibo_next.actor_tier() is not null
$$;
create function ibo_next.my_served_tops() returns setof ibo_next.served_tops
language sql stable security definer set search_path='' as $$
 select t.* from ibo_next.served_tops t join ibo_next.legend_members l on l.id=t.legend_id
 where l.user_id=auth.uid() and l.active and ibo_next.actor_tier() is not null order by t.top_date desc,t.id desc
$$;
create function ibo_next.add_served_top(p_top text,p_date date,p_track text,p_city text,p_uf text,p_country text) returns bigint
language plpgsql security definer set search_path='' as $$
declare v_legend bigint; v_id bigint;
begin
 if ibo_next.actor_tier() is null then raise exception 'Acesso negado'; end if;
 select id into v_legend from ibo_next.legend_members where user_id=auth.uid() and active for update;
 if not found then raise exception 'Acesso negado'; end if;
 if p_date is null or p_date>current_date or exists(select 1 from unnest(array[p_top,p_track,p_city,p_country]) s where s is null or length(btrim(s)) not between 1 and 120) or length(p_uf)>30 then raise exception 'Dados inválidos'; end if;
 insert into ibo_next.served_tops(legend_id,top,top_date,track,city,uf,country)
 values(v_legend,btrim(p_top),p_date,btrim(p_track),btrim(p_city),nullif(btrim(p_uf),''),btrim(p_country)) returning id into v_id;
 insert into ibo_next.audit(actor,action,subject) values(auth.uid(),'legend.top.add',v_id::text);
 return v_id;
end $$;
create function ibo_next.my_notifications() returns table(id bigint,kind text,created_at timestamptz,read_at timestamptz)
language sql stable security definer set search_path='' as $$
 select n.id,n.kind,n.created_at,n.read_at from ibo_next.notifications n where n.recipient=auth.uid() and ibo_next.actor_tier() is not null order by n.created_at desc,n.id desc limit 100
$$;
create function ibo_next.read_notification(p_id bigint) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if ibo_next.actor_tier() is null then return false; end if;
 update ibo_next.notifications set read_at=coalesce(read_at,now()) where recipient=auth.uid() and id=p_id;
 return found;
end $$;
revoke all on all functions in schema ibo_next from public,anon,authenticated;
commit;
