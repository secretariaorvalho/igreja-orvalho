// Synthetic UI rehearsal; server authorization remains authoritative.
export function createAdminRehearsal(){
 const accounts=[{id:'general',name:'Administrador Geral fictício',tier:'general'},{id:'admin',name:'Administrador fictício',tier:'admin'},{id:'other',name:'Administrador de exemplo',tier:'admin'},{id:'common',name:'Membro de exemplo',tier:'common'}];
 const requests=[];let seq=0;
 const reason=v=>{const s=String(v??'').trim();if(!s||s.length>1000)throw Error('Informe a justificativa.');return s;};
 const allowed=actor=>['admin','general'].includes(actor)&&accounts.find(a=>a.id===actor)?.tier===actor;
 function targets(actor,action){if(!allowed(actor)||!['appoint','revoke'].includes(action))return [];return accounts.filter(a=>a.id!==actor&&a.tier===(action==='appoint'?'common':'admin')&&!requests.some(r=>r.target===a.id&&r.status==='pending')).map(a=>({...a}));}
 return {targets,list:actor=>allowed(actor)?requests.filter(r=>actor==='general'||r.requester===actor).map(r=>({...r})):[],request(actor,target,action,why){const a=targets(actor,action).find(x=>x.id===target);if(!a)throw Error('Solicitação não autorizada.');requests.push({id:++seq,requester:actor,target,targetName:a.name,action,reason:reason(why),status:'pending'});return seq;},decide(actor,id,approve,why){const r=requests.find(x=>x.id===id);if(actor!=='general'||!allowed(actor)||!r||r.status!=='pending'||r.requester===actor||r.target===actor||typeof approve!=='boolean')throw Error('Decisão não autorizada.');const a=accounts.find(x=>x.id===r.target);if(a.tier!==(r.action==='appoint'?'common':'admin'))throw Error('Solicitação desatualizada.');r.decisionReason=reason(why);r.status=approve?'approved':'rejected';if(approve)a.tier=r.action==='appoint'?'admin':'common';}};
}
