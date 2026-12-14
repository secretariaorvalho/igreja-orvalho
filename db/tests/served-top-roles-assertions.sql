begin;
do $test$ begin
if has_function_privilege('anon','public.ibo_add_served_top_roles(text,date,date,text,text,text,text,text[])','EXECUTE') then raise exception 'Anonymous write';end if;
begin perform ibo_next.add_served_top_roles('1','2020-01-01','2020-01-02','Teste','BH','MG','Brasil',array['Inválida']);raise exception 'Invalid role accepted';exception when raise_exception then if sqlerrm<>'Funções inválidas' then raise;end if;end;
begin perform ibo_next.add_served_top_roles('1','2020-01-01','2020-01-02','Teste','BH','MG','Brasil',array['Voz']);raise exception 'Unauthorized write';exception when raise_exception then if sqlerrm<>'Acesso negado' then raise;end if;end;
if exists(select 1 from ibo_next.my_served_top_roles()) then raise exception 'Unauthenticated read';end if;
end $test$;
rollback;
