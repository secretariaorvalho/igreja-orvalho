import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {normalizeVideo,trainingFileType,maxFileBytes,departmentFolders,DEPARTMENT_SECTIONS,renderTraining} from '../training.mjs';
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
 assert.match(html,/data-read="departments" data-module-title="Departamentos"/);assert.match(js,/await renderTraining/);assert.match(js,/church_training:/);assert.match(js,/section=params\.get\('section'\)==='training'\?'departments'/);
});
test('migration denies direct table access, scopes file storage and never creates a public bucket',()=>{
 const sql=readFileSync(new URL('../db/design-training.sql',import.meta.url),'utf8');
 assert.match(sql,/training_lessons enable row level security/);
 assert.match(sql,/training_progress enable row level security/);
 assert.match(sql,/ibo_training_download[\s\S]*training_storage_allowed\(name,false\)/);
 assert.match(sql,/values\('ibo-training','ibo-training',false,10485760/);
 assert.match(sql,/training_report[\s\S]*training_manage\(l.department\)/);
});

test('personal folders reflect membership, management folders reflect permission independently',()=>{
 const rows=[{department:'Louvor',is_member:true,can_manage:false},{department:'Mídia',is_member:true,can_manage:true},{department:'Infantil',is_member:false,can_manage:true}];
 assert.deepEqual(departmentFolders(rows).map(r=>r.department),['Louvor','Mídia']);
 assert.deepEqual(departmentFolders(rows,true).map(r=>r.department),['Mídia','Infantil']);
 assert.deepEqual(departmentFolders([{department:'Jornada',is_member:false,can_manage:true}]),[]);
 assert.deepEqual(departmentFolders([]),[]);
 assert.deepEqual(DEPARTMENT_SECTIONS.map(s=>s.label),['Treinamentos','Escala','Insights']);
});
test('department folder navigation and empty sections keep personal and management modes separate',async()=>{
 class El {
  constructor(tag){this.tagName=tag;this.children=[];this.textContent='';this.isConnected=true;}
  append(...children){this.children.push(...children);}
  replaceChildren(){this.children=[];}
  setAttribute(){}
 }
 const previous=globalThis.document;
 globalThis.document={createElement:tag=>new El(tag)};
 try{
 const output=new El('div'),status=new El('p');
 const folders=[{department:'Louvor',is_member:true,can_manage:false},{department:'Mídia',is_member:false,can_manage:true}];
 const client={auth:{getUser:async()=>({data:{user:{id:'test'}}})},rpc:async name=>({data:name==='ibo_department_folders'?folders:[]}),storage:{from:()=>({})}};
 const find=(n,test)=>test(n)?n:n.children.map(c=>find(c,test)).find(Boolean);
 const has=(label)=>Boolean(find(output,n=>n.textContent===label));
 const click=async label=>{const b=find(output,n=>n.tagName==='button'&&(n.textContent===label||n.children.some(c=>c.textContent===label)));assert.ok(b,label);await b.onclick();};
 await renderTraining({client,output,status,live:()=>true});
 assert.ok(has('Louvor'));assert.ok(!has('Mídia'));
 await click('Louvor');for(const s of DEPARTMENT_SECTIONS)assert.ok(has(s.label));
 await click('Insights');assert.ok(has('Nenhum conteúdo disponível nesta pasta.'));
 await click('Departamentos');assert.ok(has('Meus departamentos'));
 await click('Gerenciar departamentos');assert.ok(has('Mídia'));assert.ok(!has('Louvor'));
 await click('Mídia');await click('Treinamentos');assert.ok(has('+ Nova aula'));
 }finally{globalThis.document=previous;}
});
