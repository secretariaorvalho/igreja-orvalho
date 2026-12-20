import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {normalizeVideo,trainingFileType,maxFileBytes} from '../training.mjs';
test('video accepts canonical YouTube URLs and rejects arbitrary or unsafe destinations',()=>{
 assert.equal(normalizeVideo('https://youtu.be/abcdefghijk?t=42'),'https://www.youtube.com/watch?v=abcdefghijk');
 assert.equal(normalizeVideo('https://www.youtube.com/shorts/abcdefghijk'),'https://www.youtube.com/watch?v=abcdefghijk');
 for(const url of ['javascript:alert(1)','http://youtu.be/abcdefghijk','https://youtube.com.evil.test/watch?v=abcdefghijk','https://youtube.com@evil.test/watch?v=abcdefghijk','https://youtu.be/abc'])assert.throws(()=>normalizeVideo(url));
 assert.equal(normalizeVideo(''),null);
});
test('file upload limits and types',()=>{
 assert.equal(trainingFileType({name:'Manual.PDF',size:100}),'application/pdf');
 assert.throws(()=>trainingFileType({name:'video.mp4',size:100}));
 assert.throws(()=>trainingFileType({name:'a.pdf',size:maxFileBytes+1}));
 assert.throws(()=>trainingFileType({name:'a.pdf',size:0}));
});
test('member panel exposes training and routes notifications into it',()=>{
 const html=readFileSync(new URL('../area-membro.html',import.meta.url),'utf8');
 const js=readFileSync(new URL('../personal-ui.mjs',import.meta.url),'utf8');
 assert.match(html,/data-read="training"/);assert.match(js,/await renderTraining/);assert.match(js,/church_training:/);
});
test('migration denies direct table access, scopes file storage and never creates a public bucket',()=>{
 const sql=readFileSync(new URL('../db/design-training.sql',import.meta.url),'utf8');
 assert.match(sql,/training_lessons enable row level security/);
 assert.match(sql,/training_progress enable row level security/);
 assert.match(sql,/ibo_training_download[\s\S]*training_storage_allowed\(name,false\)/);
 assert.match(sql,/values\('ibo-training','ibo-training',false,10485760/);
 assert.match(sql,/training_report[\s\S]*training_manage\(l.department\)/);
});
