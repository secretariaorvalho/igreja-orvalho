// Rejeição de solicitações: botão "Rejeitar" (com motivo) e lista de rejeitados com "Reabrir".
// Toda a autorização é feita no banco; este módulo só conduz a tela.
export function createRejections({call,kind,container,isCurrent,reload,setStatus,onCount}){
 const node=(tag,text,cls)=>{const n=document.createElement(tag);if(text!=null)n.textContent=String(text);if(cls)n.className=cls;return n;};
 const fmt=v=>{const d=new Date(v);return Number.isNaN(d.getTime())?'—':d.toLocaleDateString('pt-BR')+' '+d.toLocaleTimeString('pt-BR',{hour:'2-digit',minute:'2-digit'});};
 let busy=false;
 const heading=node('h2','Rejeitados');
 const note=node('p','Solicitações rejeitadas ficam aqui. Você pode reabrir uma delas para voltar à fila de aprovação.');
 const list=node('div');
 container.replaceChildren(heading,note,list);
 async function render(){
  const rows=await call('ibo_list_rejections');
  if(!isCurrent())return;
  list.replaceChildren();
  const mine=Array.isArray(rows)?rows.filter(r=>r.kind===kind):[];if(onCount)onCount(mine.length);
  for(const r of mine){
   const card=node('article',null,'request');
   card.append(node('h3',r.full_name),node('p','Motivo: '+r.reason),node('p','Rejeitado em '+fmt(r.rejected_at)));
   const reopen=node('button','Reabrir','action');reopen.type='button';
   reopen.onclick=async()=>{
    if(busy||!confirm('Reabrir esta solicitação? Ela voltará para a fila de aprovação.'))return;
    busy=true;reopen.disabled=true;
    try{if(await call('ibo_reopen_rejection',{p_id:r.id})!==true)throw Error();if(isCurrent()){await reload();setStatus('Solicitação reaberta.');}}
    catch{if(isCurrent())setStatus('Não foi possível reabrir a solicitação.');}
    finally{busy=false;reopen.disabled=false;}
   };
   card.append(reopen);list.append(card);
  }
  if(!mine.length)list.append(node('p','Nenhuma solicitação rejeitada.'));
 }
 function rejectButton(r){
  const b=node('button','Rejeitar','action');b.type='button';
  b.onclick=async()=>{
   if(busy)return;
   const reason=(prompt('Motivo da rejeição (mínimo 3 caracteres). O solicitante poderá ver este motivo:')||'').trim();
   if(!reason)return;
   if(reason.length<3||reason.length>300){setStatus('O motivo deve ter entre 3 e 300 caracteres.');return;}
   busy=true;b.disabled=true;
   try{const id=await call('ibo_reject_request',{p_kind:kind,p_user:r.user_id,p_version:r.updated_at,p_reason:reason});if(!Number.isSafeInteger(Number(id)))throw Error();if(isCurrent()){await reload();setStatus('Solicitação rejeitada e guardada em Rejeitados.');}}
   catch{if(isCurrent())setStatus('Não foi possível rejeitar. Atualize a lista e tente novamente.');}
   finally{busy=false;b.disabled=false;}
  };
  return b;
 }
 return {render,rejectButton};
}
