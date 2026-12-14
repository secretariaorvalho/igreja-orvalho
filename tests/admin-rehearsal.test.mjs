import test from 'node:test';import assert from 'node:assert/strict';import {createAdminRehearsal} from '../admin-rehearsal.mjs';
test('admin requests and general approves',()=>{const m=createAdminRehearsal();const id=m.request('admin','common','appoint','teste');assert.equal(m.list('admin')[0].status,'pending');m.decide('general',id,true,'ok');assert.equal(m.list('admin')[0].status,'approved');assert.ok(m.targets('admin','revoke').some(x=>x.id==='common'));});
test('admin cannot decide',()=>{const m=createAdminRehearsal();const id=m.request('admin','common','appoint','teste');assert.throws(()=>m.decide('admin',id,true,'ok'));});
test('common cannot submit',()=>{const m=createAdminRehearsal();assert.throws(()=>m.request('common','other','revoke','teste'));assert.deepEqual(m.list('common'),[]);});
test('general protected',()=>{const m=createAdminRehearsal();assert.throws(()=>m.request('admin','general','revoke','teste'));});
test('duplicate pending rejected',()=>{const m=createAdminRehearsal();m.request('admin','common','appoint','teste');assert.throws(()=>m.request('admin','common','appoint','teste'));});
test('rejection preserves tier',()=>{const m=createAdminRehearsal();const id=m.request('admin','other','revoke','teste');m.decide('general',id,false,'não');assert.ok(m.targets('admin','revoke').some(x=>x.id==='other'));});
