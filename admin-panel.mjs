// Local interactive rehearsal only. Never calls production.
import {createAdminRehearsal} from './admin-rehearsal.mjs';
const model=createAdminRehearsal();
const el=id=>document.getElementById(id);
const form=el('request'), actor=el('actor'), status=el('status');
function node(tag,text){const n=document.createElement(tag);n.textContent=text;return n;}
function render(){
 const role=actor.value;
 el('request-section').hidden=role==='common';
 const target=form.elements.target;target.replaceChildren();
 for(const a of model.targets(role,form.elements.action.value)){const o=node('option',a.name);o.value=a.id;target.append(o);}
 form.querySelector('button').disabled=!target.options.length;
 const rows=el('requests');rows.replaceChildren();
 for(const r of model.list(role)){
 const card=node('article','');card.append(node('h3',r.action==='appoint'?'Nomeação':'Revogação'),node('p',r.targetName),node('p',r.reason),node('p',({pending:'Pendente',approved:'Aprovada',rejected:'Recusada'})[r.status]));
 if(r.decisionReason)card.append(node('p',r.decisionReason));
 if(role==='general'&&r.status==='pending'&&r.requester!==role){
 const input=node('textarea','');input.placeholder='Justificativa da decisão';input.maxLength=1000;card.append(input);
 for(const [approve,label] of [[true,'Aprovar'],[false,'Recusar']]){const b=node('button',label);b.type='button';b.addEventListener('click',()=>{try{model.decide(role,r.id,approve,input.value);status.textContent='Decisão registrada na simulação.';render();}catch(e){status.textContent=e.message;}});card.append(b);}
 }rows.append(card);}
 if(!rows.children.length)rows.append(node('p','Nenhuma solicitação disponível.'));
}
actor.addEventListener('change',render);form.elements.action.addEventListener('change',render);
form.addEventListener('submit',e=>{e.preventDefault();try{model.request(actor.value,form.elements.target.value,form.elements.action.value,form.elements.reason.value);form.elements.reason.value='';status.textContent='Solicitação registrada na simulação.';render();}catch(e){status.textContent=e.message;}});
render();
