import test from "node:test";
import assert from "node:assert/strict";
import {planEventReminders as plan} from "../notification-schedule.mjs";
test("culto 18h: 09h e 16h Brasília",()=>assert.deepEqual(plan({startsAt:"2026-12-20T18:00:00-03:00"}).map(s=>s.at),["2026-12-20T12:00:00.000Z","2026-12-20T19:00:00.000Z"]));
test("especial 19h30: inclui 14h30",()=>assert.deepEqual(plan({startsAt:"2026-12-20T19:30:00-03:00",fiveHours:true}).map(s=>s.at),["2026-12-20T12:00:00.000Z","2026-12-20T17:30:00.000Z","2026-12-20T20:30:00.000Z"]));
test("culto 09h: lembrete às 07h",()=>assert.deepEqual(plan({startsAt:"2026-12-20T09:00:00-03:00"}).map(s=>s.at),["2026-12-20T10:00:00.000Z"]));
test("culto 11h: evita duplicidade",()=>assert.equal(plan({startsAt:"2026-12-20T11:00:00-03:00"}).length,1));
test("preferências desligadas",()=>assert.deepEqual(plan({startsAt:"2026-12-20T18:00:00-03:00",morning:false,twoHours:false}),[]));
test("rejeita fuso ambíguo",()=>assert.throws(()=>plan({startsAt:"2026-12-20T18:00:00"})));
