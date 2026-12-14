import {createIboApi} from './ibo-api.mjs';
// Intentionally disabled until explicit activation and verified server grants.
const enabled=false;
const client=enabled?window.supabase?.createClient("https://vjctainlubvwtwbonwbu.supabase.co","sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr"):null;
const api=createIboApi(client,{enabled});
const root=document.querySelector('[data-ibo-personal]');
const status=root?.querySelector('[role=status]');
const output=root?.querySelector('[data-output]');
let generation=0;
const labels={full_name:'Nome',member_id:'Cadastro',birth_date:'Nascimento',phone:'Telefone',email:'E-mail',cell_name:'Célula',ministry:'Ministério',lgnd_number:'Nº LGND',top:'TOP',top_date:'Data',track:'Track',city:'Cidade',uf:'UF',country:'País',day:'Dia',month:'Mês',direction:'Vínculo',kind:'Tipo',created_at:'Recebida em',read_at:'Lida em'};
const month=()=>Number(new Intl.DateTimeFormat('en-US',{month:'numeric',timeZone:'America/Sao_Paulo'}).format(new Date()));
const readers={member:()=>api.member(),legend:()=>api.legend(),tops:()=>api.tops(),prayer:()=>api.prayer(),memberBirthdays:()=>api.memberBirthdays(month()),legendBirthdays:()=>api.legendBirthdays(month()),notifications:()=>api.notifications()};
function clear(){generation++;output?.replaceChildren();}
function render(rows){
 if(!Array.isArray(rows))throw Error('Resposta inválida');
 output.replaceChildren();
 for(const row of rows){
  const item=document.createElement('dl');
  for(const [key,label] of Object.entries(labels)){
   if(!(key in row))continue;
   const dt=document.createElement('dt');dt.textContent=label;
   const dd=document.createElement('dd');dd.textContent=String(row[key]??'—');
   item.append(dt,dd);
  }
  output.append(item);
 }
}
async function load(key){
 clear();const current=generation;status.textContent='Consultando...';
 try{const rows=await readers[key]();if(current!==generation)return;render(rows);status.textContent=rows.length?'Consulta concluída.':'Nenhum registro disponível.';}
 catch{if(current===generation){clear();status.textContent='Não foi possível consultar. Verifique sua sessão e autorização.';}}
}
if(root){
 root.querySelectorAll('[data-read]').forEach(b=>{b.disabled=!enabled;b.addEventListener('click',()=>load(b.dataset.read));});
 if(!enabled)status.textContent='Integração preparada. Acesso real ainda desativado.';
 if(client)client.auth.onAuthStateChange(()=>{clear();status.textContent='Sessão atualizada. Consulte novamente.';});
 window.addEventListener('pagehide',clear);
}
