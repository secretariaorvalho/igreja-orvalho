import test from 'node:test';import assert from 'node:assert/strict';import {createCommonUser,validateCreation} from '../common-user-policy.mjs';
const valid={nome:'Teste Usuário',email:'teste@example.invalid',senha:'synthetic123',papel:'secretaria'};
test('admin role rejected before account creation',async()=>{let created=0;await assert.rejects(createCommonUser({...valid,papel:'admin'},{authorize:async()=>true,createPending:async()=>++created}),/aprovação/);assert.equal(created,0);});
test('general role rejected',()=>assert.throws(()=>validateCreation({...valid,papel:'general'})));
test('unauthorized caller cannot create',async()=>{let created=0;await assert.rejects(createCommonUser(valid,{authorize:async()=>false,createPending:async()=>++created}),/Acesso negado/);assert.equal(created,0);});
test('leader requires cell',()=>assert.throws(()=>validateCreation({...valid,papel:'lider'}),/Célula/));
test('valid common user finalized',async()=>{let payload;assert.deepEqual(await createCommonUser(valid,{authorize:async()=>true,createPending:async()=> 'id',finalize:async(id,p)=>{payload={id,...p}}}),{ok:true});assert.deepEqual(payload,{id:'id',nome:'Teste Usuário',papel:'secretaria',celula_id:null});});
test('failed finalize leaves pending account without claiming success',async()=>{await assert.rejects(createCommonUser(valid,{authorize:async()=>true,createPending:async()=> 'id',finalize:async()=>{throw Error('private')}}),/Conta pendente/);});
