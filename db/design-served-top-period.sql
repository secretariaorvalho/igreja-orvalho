-- Preserve existing dates without inventing end dates.
begin;
alter table ibo_next.served_tops add column top_end_date date;
alter table ibo_next.served_tops add constraint served_top_period_valid check(top_end_date is null or top_end_date>=top_date);
create function ibo_next.add_served_top_period(p_top text,p_date date,p_end_date date,p_track text,p_city text,p_uf text,p_country text) returns bigint
language plpgsql security definer set search_path='' as $$
declare v_id bigint;
begin
 if p_end_date is null or p_date is null or p_end_date<p_date or p_end_date>current_date then raise exception 'Período inválido'; end if;
 v_id:=ibo_next.add_served_top(p_top,p_date,p_track,p_city,p_uf,p_country);
 update ibo_next.served_tops set top_end_date=p_end_date where id=v_id;
 return v_id;
end $$;
create function public.ibo_add_served_top_period(p_top text,p_date date,p_end_date date,p_track text,p_city text,p_uf text,p_country text) returns bigint
language sql security invoker set search_path='' as $$ select ibo_next.add_served_top_period(p_top,p_date,p_end_date,p_track,p_city,p_uf,p_country) $$;
create function public.ibo_my_served_top_periods() returns table(id bigint,top text,top_date date,top_end_date date,track text,city text,uf text,country text)
language sql stable security invoker set search_path='' as $$ select t.id,t.top,t.top_date,t.top_end_date,t.track,t.city,t.uf,t.country from ibo_next.my_served_tops() t $$;
revoke all on function ibo_next.add_served_top_period(text,date,date,text,text,text,text),public.ibo_add_served_top_period(text,date,date,text,text,text,text),public.ibo_my_served_top_periods() from public,anon,authenticated;
grant execute on function ibo_next.add_served_top_period(text,date,date,text,text,text,text),public.ibo_add_served_top_period(text,date,date,text,text,text,text),public.ibo_my_served_top_periods() to authenticated;
commit;
