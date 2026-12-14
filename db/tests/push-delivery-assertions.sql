begin;
do $test$ begin
if exists(select 1 from ibo_next.reserve_push_batch(50)) then raise exception 'Dispatch enabled by default'; end if;
if has_function_privilege('authenticated','public.ibo_reserve_push_batch(integer)','EXECUTE') or has_function_privilege('anon','public.ibo_reserve_push_batch(integer)','EXECUTE') then raise exception 'Worker endpoint exposed'; end if;
if has_table_privilege('authenticated','ibo_next.push_deliveries','SELECT') then raise exception 'Delivery table exposed'; end if;
end $test$;
rollback;
