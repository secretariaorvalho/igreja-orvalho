
do $test$
declare pid bigint;rid bigint;need bigint;orig bigint;other bigint;cover bigint;denied boolean;result jsonb;
begin
 perform set_config('test.uid','00000000-0000-0000-0000-000000000099',true);
 result:=public.ibo_schedule_action('Mídia','role','{"name":"Projeção"}');rid:=(result->>'id')::bigint;
 perform public.ibo_schedule_action('Mídia','qualify',jsonb_build_object('role_id',rid,'member_id',1,'enabled',true));
 perform public.ibo_schedule_action('Mídia','qualify',jsonb_build_object('role_id',rid,'member_id',2,'enabled',true));
 result:=public.ibo_schedule_action('Mídia','create_period',jsonb_build_object('first_day',current_date,'last_day',current_date+15));pid:=(result->>'period_id')::bigint;
 for i in 11..13 loop
 perform public.ibo_schedule_action('Mídia','need',jsonb_build_object('period_id',pid,'event_id',i,'role_id',rid,'quantity',1));
 end loop;
 perform public.ibo_schedule_action('Mídia','open',jsonb_build_object('period_id',pid));
 perform set_config('test.uid','00000000-0000-0000-0000-000000000001',true);
 perform public.ibo_schedule_action('Mídia','availability',jsonb_build_object('period_id',pid,'dates','{"11":true,"12":true,"13":false}'::jsonb));
 perform set_config('test.uid','00000000-0000-0000-0000-000000000002',true);
 perform public.ibo_schedule_action('Mídia','availability',jsonb_build_object('period_id',pid,'dates','{"11":true,"12":true,"13":true}'::jsonb));
 perform set_config('test.uid','00000000-0000-0000-0000-000000000004',true);
 perform public.ibo_schedule_action('Mídia','availability',jsonb_build_object('period_id',pid,'dates','{"11":true,"12":true,"13":true}'::jsonb));
 denied:=false;begin perform public.ibo_schedule_action('Mídia','generate',jsonb_build_object('period_id',pid));exception when others then denied:=true;end;if not denied then raise exception 'member could generate';end if;
 perform set_config('test.uid','00000000-0000-0000-0000-000000000003',true);
 denied:=false;begin perform public.ibo_schedule_snapshot('Mídia',false,pid);exception when others then denied:=true;end;if not denied then raise exception 'outsider could read';end if;
 perform set_config('test.uid','00000000-0000-0000-0000-000000000099',true);
 perform public.ibo_schedule_action('Mídia','generate',jsonb_build_object('period_id',pid));
 if (select count(*) from ibo_next.schedule_assignments)<>3 then raise exception 'expected three filled slots';end if;
 if exists(select 1 from ibo_next.schedule_assignments a join ibo_next.schedule_needs n on n.id=a.need_id where a.member_id=4 or (n.event_id=13 and a.member_id=1)) then raise exception 'ineligible or unavailable assignment';end if;
 if (select count(distinct member_id) from ibo_next.schedule_assignments)<>2 then raise exception 'expected balanced assignments';end if;
 perform public.ibo_schedule_action('Mídia','publish',jsonb_build_object('period_id',pid));
 select n.id,a.member_id into need,orig from ibo_next.schedule_needs n join ibo_next.schedule_assignments a on a.need_id=n.id where n.event_id=11;other:=case orig when 1 then 2 else 1 end;
 perform set_config('test.uid','00000000-0000-0000-0000-00000000000'||orig,true);
 result:=public.ibo_schedule_action('Mídia','cover_request',jsonb_build_object('period_id',pid,'need_id',need,'slot',1));cover:=(result->>'id')::bigint;
 perform set_config('test.uid','00000000-0000-0000-0000-000000000004',true);
 denied:=false;begin perform public.ibo_schedule_action('Mídia','cover_accept',jsonb_build_object('period_id',pid,'cover_id',cover));exception when others then denied:=true;end;if not denied then raise exception 'unqualified cover';end if;
 perform set_config('test.uid','00000000-0000-0000-0000-00000000000'||other,true);
 perform public.ibo_schedule_action('Mídia','cover_accept',jsonb_build_object('period_id',pid,'cover_id',cover));
 if not exists(select 1 from ibo_next.schedule_assignments where need_id=need and member_id=other) or not exists(select 1 from ibo_next.schedule_covers where id=cover and requester=orig and accepted_by=other and state='accepted') then raise exception 'coverage not applied';end if;
 denied:=false;begin perform public.ibo_schedule_action('Mídia','cover_accept',jsonb_build_object('period_id',pid,'cover_id',cover));exception when others then denied:=true;end;if not denied then raise exception 'duplicate coverage';end if;
 if has_table_privilege('authenticated','ibo_next.schedule_assignments','SELECT') or has_function_privilege('anon','public.ibo_schedule_action(text,text,jsonb)','EXECUTE') then raise exception 'privilege leak';end if;
 raise notice 'Schedule workflow verified: roles, availability, generation, publication, scope, covering and double acceptance.';
end $test$;
