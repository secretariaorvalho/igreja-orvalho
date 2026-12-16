import test from 'node:test';import assert from 'node:assert/strict';import {prayerCoverage} from '../prayer-network.mjs';
const p=[{id:'1',gender:'Masculino'},{id:'2',gender:'Masculino'},{id:'3',gender:'Feminino'},{id:'4',gender:'Feminino'}];
test('published coverage counts newcomers by gender',()=>{const r=prayerCoverage(p,[{from:'1',to:'2'},{from:'2',to:'1'}]);assert.equal(r.total,2);assert.equal(r.men,0);assert.equal(r.women,2);});
test('coverage excludes invalid or stale edges',()=>{const r=prayerCoverage(p,[{from:'1',to:'2'},{from:'2',to:'9'},{from:'3',to:'4'},{from:'4',to:'3'}]);assert.equal(r.total,2);assert.equal(r.men,2);});
test('empty publication includes all eligible people',()=>assert.equal(prayerCoverage(p,[]).total,4));
test('fully connected publication has zero missing',()=>assert.equal(prayerCoverage(p,[{from:'1',to:'2'},{from:'2',to:'1'},{from:'3',to:'4'},{from:'4',to:'3'}]).total,0));
