import test from 'node:test';
import assert from 'node:assert/strict';
import {buildSlots,availabilitySummary} from '../schedule.mjs';
test('schedule preserves uncovered slots and matches assignment by need and slot',()=>{
 const slots=buildSlots([{id:1,quantity:2},{id:2,quantity:1}],[{need_id:1,slot:2,member_id:3}]);
 assert.equal(slots.length,3);assert.equal(slots[0].assignment,null);assert.equal(slots[1].assignment.member_id,3);assert.equal(slots[2].assignment,null);
});
test('an explicit unavailable date counts as a response, missing response does not',()=>{
 const rows=availabilitySummary([{id:1},{id:2}],[{id:3},{id:4}],[{member_id:1,event_id:3,available:false},{member_id:1,event_id:4,available:true}]);
 assert.deepEqual(rows.map(x=>[x.answered,x.total]),[[2,2],[0,2]]);
});
