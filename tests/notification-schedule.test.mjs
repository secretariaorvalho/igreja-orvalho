import test from "node:test";
import assert from "node:assert/strict";
import {planEventReminders as plan} from "../notification-schedule.mjs";
test("culto regular 18h: 08h e 17h Brasília",()=>assert.deepEqual(plan({startsAt:"2026-12-20T18:00:00-03:00"}).map(s=>s.at),["2026-12-20T11:00:00.000Z","2026-12-20T20:00:00.000Z"]));
test("evento especial 19h30: inclui 14h30",()=>assert.deepEqual(plan({startsAt:"2026-12-20T19:30:00-03:00",fiveHours:true}).map(s=>s.at),["2026-12-20T11:00:00.000Z","2026-12-20T17:30:00.000Z","2026-12-20T21:30:00.000Z"]));
test("culto 09h: evita duplicidade e madrugada",()=>assert.equal(plan({startsAt:"2026-12-20T09:00:00-03:00",fiveHours:true}).length,1));
test("preferências desligadas",()=>assert.deepEqual(plan({startsAt:"2026-12-20T18:00:00-03:00",morning:false,oneHour:false}),[]));
test("rejeita fuso ambíguo",()=>assert.throws(()=>plan({startsAt:"2026-12-20T18:00:00"})));
