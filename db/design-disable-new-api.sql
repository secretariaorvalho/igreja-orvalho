-- Emergency disable for new API only, not a legacy rollback.
begin;
revoke all on function public.ibo_my_member() from public,anon,authenticated;
revoke all on function public.ibo_my_legend() from public,anon,authenticated;
revoke all on function public.ibo_my_served_tops() from public,anon,authenticated;
revoke all on function public.ibo_add_served_top(text,date,text,text,text,text) from public,anon,authenticated;
revoke all on function public.ibo_my_prayer() from public,anon,authenticated;
revoke all on function public.ibo_member_birthdays(integer) from public,anon,authenticated;
revoke all on function public.ibo_legend_birthdays(integer) from public,anon,authenticated;
revoke all on function public.ibo_my_notifications() from public,anon,authenticated;
revoke all on function public.ibo_read_notification(bigint) from public,anon,authenticated;
revoke all on function public.ibo_list_content(text,text) from public,anon,authenticated;
revoke all on function public.ibo_register_event(bigint,boolean) from public,anon,authenticated;
revoke all on function public.ibo_list_admin_requests() from public,anon,authenticated;
revoke all on function public.ibo_request_admin(uuid,text,text) from public,anon,authenticated;
revoke all on function public.ibo_decide_admin(bigint,boolean,text) from public,anon,authenticated;
revoke all on function public.ibo_can_create_common_user() from public,anon,authenticated;
-- Include newer wrappers if present; only IBO-prefixed functions.
do $block$ declare f record; begin
 for f in select p.oid::regprocedure as signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and left(p.proname,4)='ibo_' loop
 execute format('revoke all on function %s from public,anon,authenticated',f.signature);
 end loop;
end $block$;
revoke all on all functions in schema ibo_next from public,anon,authenticated;
revoke all on schema ibo_next from public,anon,authenticated;
commit;
