begin;
create function ibo_next.legend_statistics() returns jsonb language plpgsql stable security definer set search_path='' as $fn$
declare result jsonb;
begin
 if coalesce(ibo_next.actor_tier(),'') not in ('admin','general') then raise exception 'Acesso negado'; end if;
 with active as (
  select l.id,case when l.birth_date is not null and l.birth_date<=current_date then extract(year from age(current_date,l.birth_date))::int end as age_years
  from ibo_next.legend_members l join ibo_next.accounts a on a.user_id=l.user_id where l.active and not a.blocked
 ), totals as (
  select a.id,a.age_years,count(t.id) as served from active a left join ibo_next.served_tops t on t.legend_id=a.id group by a.id,a.age_years
 ), age_groups as (
  select n,label,(select count(*) from totals t where case when n=6 then t.age_years is null else t.age_years between lo and hi end) as total
  from (values (0,'Até 17 anos',0,17),(1,'18 a 29 anos',18,29),(2,'30 a 39 anos',30,39),(3,'40 a 49 anos',40,49),(4,'50 a 59 anos',50,59),(5,'60 anos ou mais',60,999),(6,'Não informado',0,0)) g(n,label,lo,hi)
 ), top_groups as (
  select n,label,(select count(*) from totals t where t.served between lo and hi) as total from (values (0,'Nenhum',0::bigint,0::bigint),(1,'1 TOP',1,1),(2,'2 a 4 TOPs',2,4),(3,'5 a 9 TOPs',5,9),(4,'10 ou mais',10,9223372036854775807)) g(n,label,lo,hi)
 ), roles as (
  select n,label,(select count(*) from ibo_next.served_tops t join active a on a.id=t.legend_id where label=any(t.served_roles)) as participations,
  (select count(distinct t.legend_id) from ibo_next.served_tops t join active a on a.id=t.legend_id where label=any(t.served_roles)) as people
  from unnest(array['ADM','Eventos','Hakunas','Intercessão','Logística','Louvor','Mídia','Segurança','Voz']) with ordinality g(label,n)
 )
 select jsonb_build_object(
 'active',(select count(*) from totals),
 'served_total',(select coalesce(sum(served),0) from totals),
 'served_average',(select coalesce(round(avg(served),1),0) from totals),
 'served_people',(select count(*) from totals where served>0),
 'unclassified',(select count(*) from ibo_next.served_tops t join active a on a.id=t.legend_id where cardinality(t.served_roles)=0),
 'age_groups',(select jsonb_agg(jsonb_build_object('label',label,'total',total) order by n) from age_groups),
 'top_groups',(select jsonb_agg(jsonb_build_object('label',label,'total',total) order by n) from top_groups),
 'roles',(select jsonb_agg(jsonb_build_object('label',label,'participations',participations,'people',people) order by n) from roles)
 ) into result;
 return result;
end $fn$;
create function public.ibo_legend_statistics() returns jsonb language sql stable security invoker set search_path='' as $fn$ select ibo_next.legend_statistics() $fn$;
revoke all on function ibo_next.legend_statistics(),public.ibo_legend_statistics() from public,anon,authenticated;
grant execute on function ibo_next.legend_statistics(),public.ibo_legend_statistics() to authenticated;
commit;
