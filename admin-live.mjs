import {createIboApi} from './ibo-api.mjs';
// No real access until deployment and authorization review.
const enabled=false;
const client=enabled?window.supabase?.createClient('https://vjctainlubvwtwbonwbu.supabase.co','sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr'):null;
const api=createIboApi(client,{enabled});
const el=id=>document.getElementById(id), form=el('request'), status=el('status'), rows=el('requests');
let revision=0,busy=false;
function clear(){revision++;rows.replaceChildren();form.reset();}
function node(tag,value){const n=document.createElement(tag);n.textContent=String(value??'');return n;}
async function refresh(){
 const token=++revision;rows.replaceChildren();
 try{const data=await api.adminRequests();if(token!==revision)return;
 if(!Array.isArray(data))throw Error('Resposta inválida');
 for(const r of data){const card=node('article','');card.append(node('h3',r.action==='appoint'?'Nomeação':'Revogação'),node('p',r.target),node('p',r.reason),node('p',r.status));
 if(r.status==='pending'){const reason=node('textarea','');reason.maxLength=1000;reason.placeholder='Justificativa';card.append(reason);
 for(const [approve,label] of [[true,'Aprovar'],[false,'Recusar']]){const b=node('button',label);b.type='button';b.addEventListener('click',()=>{if(!reason.value.trim())return;mutate(()=>api.decideAdmin({id:r.id,approve,reason:reason.value.trim()}));});card.append(b);}}
 rows.append(card);}status.textContent=data.length?'Solicitações consultadas.':'Nenhuma solicitação disponível.';
 }catch{if(token===revision)status.textContent='Não foi possível consultar as solicitações.';}
}
async function mutate(fn){if(busy||!enabled)return;busy=true;const token=revision;try{await fn();if(token===revision){form.reset();await refresh();}}catch{if(token===revision)status.textContent='Operação não confirmada. Verifique sua autorização.';}finally{busy=false;}}
if(enabled&&client){form.querySelector('fieldset').disabled=false;el('refresh').disabled=false;el('refresh').addEventListener('click',refresh);form.addEventListener('submit',e=>{e.preventDefault();const data=Object.fromEntries(new FormData(form));mutate(()=>api.requestAdmin(data));});client.auth.onAuthStateChange(()=>{clear();status.textContent='Sessão atualizada. Consulte novamente.';});window.addEventListener('pagehide',clear);}
