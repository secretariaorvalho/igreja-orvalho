import {createIboApi} from './ibo-api.mjs';
// No real access until deployment and authorization review.
const enabled=typeof window.supabase?.createClient==='function';
const client=enabled?window.supabase?.createClient('https://vjctainlubvwtwbonwbu.supabase.co','sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr'):null;
const api=createIboApi(client,{enabled});
const el=id=>document.getElementById(id), form=el('request'), status=el('status'), rows=el('requests');
let revision=0,busy=false,authorized=false,canDecide=false,currentUser=null;
function clear(){revision++;rows.replaceChildren();form.reset();}
function node(tag,value){const n=document.createElement(tag);n.textContent=String(value??'');return n;}
async function refresh(){
 const token=++revision;rows.replaceChildren();
 try{const data=await api.adminRequests();if(token!==revision)return;
 if(!Array.isArray(data))throw Error('Resposta inválida');
 for(const r of data){const card=node('article','');card.append(node('h3',r.action==='appoint'?'Nomeação':'Revogação'),node('p',r.target),node('p',r.reason),node('p',r.status));
 if(r.status==='pending' && canDecide && r.requester!==currentUser && r.target!==currentUser){const reason=node('textarea','');reason.maxLength=1000;reason.placeholder='Justificativa';card.append(reason);
 for(const [approve,label] of [[true,'Aprovar'],[false,'Recusar']]){const b=node('button',label);b.type='button';b.addEventListener('click',()=>{if(!reason.value.trim())return;mutate(()=>api.decideAdmin({id:r.id,approve,reason:reason.value.trim()}));});card.append(b);}}
 rows.append(card);}status.textContent=data.length?'Solicitações consultadas.':'Nenhuma solicitação disponível.';
 }catch{if(token===revision)status.textContent='Não foi possível consultar as solicitações.';}
}
async function mutate(fn){if(busy||!authorized)return;busy=true;const token=revision;try{await fn();if(token===revision){form.reset();await refresh();}}catch{if(token===revision)status.textContent='Operação não confirmada. Verifique sua autorização.';}finally{busy=false;}}
if(enabled&&client){form.querySelector('fieldset').disabled=true;el('refresh').disabled=true;el('refresh').addEventListener('click',refresh);form.addEventListener('submit',e=>{e.preventDefault();const data=Object.fromEntries(new FormData(form));if(canDecide){if(!window.confirm('Confirmar '+(data.action==='appoint'?'nomeação':'revogação')+' direta deste usuário?'))return;mutate(()=>api.directAdmin(data));}else mutate(()=>api.requestAdmin(data));});async function check(){clear();const token=revision;authorized=false;canDecide=false;form.querySelector('fieldset').disabled=true;el('refresh').disabled=true;try{const {data,error}=await client.auth.getUser();if(error||!data?.user?.id)throw Error('Sessão');if(token!==revision)return;currentUser=data.user.id;const result=await client.rpc('ibo_my_access_tier');if(token!==revision)return;authorized=!result.error&&['admin','general'].includes(result.data);canDecide=authorized&&result.data==='general';form.querySelector('legend').textContent=canDecide?'Decisão direta do Administrador Geral':'Nova solicitação';form.querySelector('button[type=submit]').textContent=canDecide?'Confirmar decisão direta':'Solicitar';form.querySelector('fieldset').disabled=!authorized;el('refresh').disabled=!authorized;status.textContent=authorized?'Acesso administrativo validado. Consulte as solicitações.':'Acesso administrativo não autorizado.';}catch{if(token===revision)status.textContent='Entre no portal para validar seu acesso.';}}client.auth.onAuthStateChange(()=>setTimeout(check,0));window.addEventListener('pageshow',check);window.addEventListener('pagehide',clear);}
