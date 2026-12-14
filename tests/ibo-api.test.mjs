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
test('TOP payload excludes supplied identity',async()=>{const c=mock();await createIboApi(c,{enabled:true}).addTop({top:'01',date:'2026-01-01',track:'A',city:'BH',country:'Brasil',user_id:'other'});assert.deepEqual(c.calls[0].args,{p_top:'01',p_date:'2026-01-01',p_track:'A',p_city:'BH',p_uf:null,p_country:'Brasil'});});
test('notification scope remains server side',async()=>{const c=mock();await createIboApi(c,{enabled:true}).readNotification(3);assert.deepEqual(c.calls[0],{name:'ibo_read_notification',args:{p_id:3}});});
