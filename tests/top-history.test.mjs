import test from 'node:test';import assert from 'node:assert/strict';import {sortServedTops} from '../top-history.mjs';
test('older TOP registered later moves to the beginning',()=>{const rows=[{id:1,top_date:'2026-12-05'},{id:2,top_date:'2026-12-12'},{id:3,top_date:'2025-10-01'}];assert.deepEqual(sortServedTops(rows).map(x=>x.id),[3,1,2]);assert.deepEqual(rows.map(x=>x.id),[1,2,3]);});
test('same date uses deterministic end date and numeric TOP',()=>{assert.deepEqual(sortServedTops([{id:1,top:'20',top_date:'2026-01-01'},{id:2,top:'3',top_date:'2026-01-01'}]).map(x=>x.id),[2,1]);});
