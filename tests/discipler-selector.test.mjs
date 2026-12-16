import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
const start=html.indexOf("                const discipulador = document.getElementById('form-discipulador');");
const end=html.indexOf("                document.getElementById('form-celula').innerHTML",start);
const code=html.slice(start,end);
const AsyncFunction=Object.getPrototypeOf(async function(){}).constructor;
function Option(text,value){this.textContent=text;this.value=value;}
async function run({id=19,known=false,resolved='Washington',changed=false}={}){
 const m={id:12,discipulador_id:id,discipulador:null};const select={options:[],value:'',add(o){this.options.push(o)},set innerHTML(v){this.options=[new Option('Nenhum',''),...(id?[new Option(known?'Washington':'Cadastro vinculado',String(id))]:[])];}};
 const app={membroEditando:m,mapaMembros:known?{19:'Washington'}:{},opcoesMembros(){return ''},async completarDiscipuladores(){if(resolved)m.disc={nome:resolved};if(changed)this.membroEditando=null;}};
 await new AsyncFunction('m','document','Option','legado',code).call(app,m,{getElementById(){return select}},Option,'');return select;
}
test('linked discipler outside directory displays resolved name and retains id',async()=>{const s=await run();assert.equal(s.value,'19');assert.equal(s.options[1].textContent,'Washington')});
test('unavailable name retains existing link without claiming deletion',async()=>{const s=await run({resolved:null});assert.equal(s.value,'19');assert.equal(s.options[1].textContent,'Discipulador vinculado')});
test('known discipler stays selected',async()=>{const s=await run({known:true});assert.equal(s.value,'19')});
test('obsolete response does not update a different profile',async()=>{const s=await run({changed:true});assert.equal(s.options.length,0)});
