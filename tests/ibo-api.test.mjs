import test from 'node:test';
import assert from 'node:assert/strict';
import {createIboApi} from '../ibo-api.mjs';
function mock({id='u1',error=null,changed=false}={}){
 const calls=[];let reads=0;
 return {calls,auth:{getUser:async()=>({data:{user:id?{id:changed&&reads++?'u2':id}:null},error:null})},rpc:async(name,args)=>{calls.push({name,args});return {data:[{id:1}],error};}};
}
test('disabled by default',async()=>{const c=mock();await assert.rejects(createIboApi(c).member(),/habilitado/);assert.equal(c.calls.length,0);});
test('reject unauthenticated',async()=>{const c=mock({id:null});await assert.rejects(createIboApi(c,{enabled:true}).member(),/Entre novamente/);assert.equal(c.calls.length,0);});
test('own member endpoint',async()=>{const c=mock();assert.deepEqual(await createIboApi(c,{enabled:true}).member(),[{id:1}]);assert.deepEqual(c.calls,[{name:'ibo_my_member',args:{}}]);});
test('server errors sanitized',async()=>{const c=mock({error:{message:'private error'}});await assert.rejects(createIboApi(c,{enabled:true}).member(),/Não foi possível/);});
test('session change discards data',async()=>{await assert.rejects(createIboApi(mock({changed:true}),{enabled:true}).member(),/Sessão alterada/);});
test('birthday month validation',()=>{assert.throws(()=>createIboApi(mock()).memberBirthdays(13),/Mês inválido/);});
test('TOP payload excludes supplied identity',async()=>{const c=mock();await createIboApi(c,{enabled:true}).addTop({top:'01',date:'2026-01-01',endDate:'2026-01-03',track:'A',city:'BH',country:'Brasil',servedRoles:['ADM','Voz'],user_id:'other'});assert.equal(c.calls[0].name,'ibo_add_served_top_roles');assert.deepEqual(c.calls[0].args,{p_top:'01',p_date:'2026-01-01',p_end_date:'2026-01-03',p_track:'A',p_city:'BH',p_uf:null,p_country:'Brasil',p_roles:['ADM','Voz']});});
test('notification scope remains server side',async()=>{const c=mock();await createIboApi(c,{enabled:true}).readNotification(3);assert.deepEqual(c.calls[0],{name:'ibo_read_notification',args:{p_id:3}});});

test('content filters',async()=>{const c=mock();await createIboApi(c,{enabled:true}).content('church','event');assert.deepEqual(c.calls[0],{name:'ibo_list_content',args:{p_audience:'church',p_kind:'event'}});});
test('invalid content filter rejected',()=>assert.throws(()=>createIboApi(mock()).content('other','event'),/Filtro inválido/));
test('register and cancel',async()=>{const c=mock();const api=createIboApi(c,{enabled:true});await api.registerEvent(9);await api.registerEvent(9,true);assert.deepEqual(c.calls.map(x=>x.args),[{p_id:9,p_cancel:false},{p_id:9,p_cancel:true}]);});
test('admin request does not accept requester override',async()=>{const c=mock();await createIboApi(c,{enabled:true}).requestAdmin({target:'u2',action:'appoint',reason:'teste',requester:'other'});assert.deepEqual(c.calls[0],{name:'ibo_request_admin',args:{p_target:'u2',p_action:'appoint',p_reason:'teste'}});});
test('admin decision delegates authorization to server',async()=>{const c=mock();await createIboApi(c,{enabled:true}).decideAdmin({id:1,approve:false,reason:'teste'});assert.deepEqual(c.calls[0],{name:'ibo_decide_admin',args:{p_id:1,p_approve:false,p_reason:'teste'}});});
test('admin endpoint disabled by default',async()=>{const c=mock();await assert.rejects(createIboApi(c).adminRequests(),/habilitado/);assert.equal(c.calls.length,0);});

test('TOP edit and deletion keep ownership server-side',async()=>{const c=mock();const api=createIboApi(c,{enabled:true});await api.editTop(5,{top:'01',date:'2026-01-01',endDate:'2026-01-03',track:'A',city:'BH',country:'Brasil',servedRoles:['Voz'],user_id:'other'});await api.deleteTop(5);assert.deepEqual(c.calls,[{name:'ibo_edit_served_top',args:{p_id:5,p_top:'01',p_date:'2026-01-01',p_end_date:'2026-01-03',p_track:'A',p_city:'BH',p_uf:null,p_country:'Brasil',p_roles:['Voz']}},{name:'ibo_delete_served_top',args:{p_id:5}}]);});
