alter table ibo_next.notifications add column if not exists dismissed_at timestamptz;
create or replace function ibo_next.my_notifications() returns table(id bigint,kind text,created_at timestamptz,read_at timestamptz) language sql stable security definer set search_path='' as $$ select n.id,n.kind,n.created_at,n.read_at from ibo_next.notifications n where n.recipient=auth.uid() and ibo_next.actor_tier() is not null and n.dismissed_at is null order by n.created_at desc,n.id desc limit 100 $$;
create or replace function ibo_next.manage_my_notifications(p_action text,p_id bigint default null) returns boolean language plpgsql security definer set search_path='' as $$ begin
if auth.uid() is null or ibo_next.actor_tier() is null then return false; end if;
if p_action='read_all' and p_id is null then update ibo_next.notifications set read_at=coalesce(read_at,now()) where recipient=auth.uid() and dismissed_at is null and read_at is null;
elsif p_action='clear_all' and p_id is null then update ibo_next.notifications set dismissed_at=now(),read_at=coalesce(read_at,now()) where recipient=auth.uid() and dismissed_at is null;
elsif p_action='dismiss' and p_id is not null then update ibo_next.notifications set dismissed_at=now(),read_at=coalesce(read_at,now()) where recipient=auth.uid() and id=p_id and dismissed_at is null; return found;
else return false; end if; return true; end $$;
create or replace function public.ibo_manage_my_notifications(p_action text,p_id bigint default null) returns boolean language sql security invoker set search_path='' as $$ select ibo_next.manage_my_notifications(p_action,p_id) $$;
revoke all on function ibo_next.manage_my_notifications(text,bigint),public.ibo_manage_my_notifications(text,bigint) from public,anon,authenticated;
grant execute on function ibo_next.manage_my_notifications(text,bigint),public.ibo_manage_my_notifications(text,bigint) to authenticated;