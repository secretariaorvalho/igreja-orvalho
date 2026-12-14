begin;
create or replace function ibo_next.legend_approve(p_user uuid,p_group bigint,p_version timestamptz) returns bigint language plpgsql security definer set search_path='' as $$ declare r ibo_next.legend_profile_requests%rowtype; v bigint; begin
if coalesce(ibo_next.actor_tier(),'') not in ('general','admin') or (p_user=auth.uid() and ibo_next.actor_tier()<>'general') then raise exception 'Acesso negado'; end if;
if p_group is null then select coalesce((select group_id from ibo_next.legend_members where user_id=p_user),(select min(id) from ibo_next.legend_groups where lower(btrim(name))=lower('Legendários IBO'))) into p_group; end if;
select * into r from ibo_next.legend_profile_requests where user_id=p_user for update;
if not found or r.updated_at is distinct from p_version then raise exception 'Cadastro alterado ou inexistente'; end if;
if not exists(select 1 from ibo_next.accounts where user_id=p_user and not blocked) then raise exception 'Conta indisponível'; end if;
if not exists(select 1 from ibo_next.legend_groups where id=p_group) then raise exception 'Grupo inválido'; end if;
perform pg_advisory_xact_lock(829015);
if exists(select 1 from ibo_next.legend_members where lower(btrim(lgnd_number))=lower(btrim(r.lgnd_number)) and user_id is distinct from p_user) then raise exception 'LGND já vinculado'; end if;
if exists(select 1 from ibo_next.legend_members where user_id=p_user and group_id<>p_group) then raise exception 'Grupo divergente'; end if;
insert into ibo_next.legend_members(user_id,group_id,full_name,lgnd_number,top,top_date,track,city,uf,country,birth_date,active) values(p_user,p_group,r.full_name,r.lgnd_number,r.top,r.top_date,r.track,r.city,r.uf,r.country,r.birth_date,true) on conflict(user_id) do update set full_name=excluded.full_name,lgnd_number=excluded.lgnd_number,top=excluded.top,top_date=excluded.top_date,track=excluded.track,city=excluded.city,uf=excluded.uf,country=excluded.country,birth_date=excluded.birth_date,active=true returning id into v;
delete from ibo_next.legend_profile_requests where user_id=p_user;
insert into ibo_next.audit(actor,action,subject) values(auth.uid(),case when p_user=auth.uid() then 'legend.profile.self_approve' else 'legend.profile.approve' end,v::text); return v; end $$;

commit;
