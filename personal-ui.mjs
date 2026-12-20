import {renderTraining} from './training.mjs';
import {createIboApi} from './ibo-api.mjs';
import {sortServedTops} from './top-history.mjs';
import {supportsPush,enablePush,disablePush,pushEnabled,devicePushStatus} from './push-client.mjs';
// Intentionally disabled until explicit activation and verified server grants.
const enabled=typeof window.supabase?.createClient==='function';
const client=enabled?window.supabase?.createClient("https://vjctainlubvwtwbonwbu.supabase.co","sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr"):null;
const api=createIboApi(client,{enabled});
const root=document.querySelector('[data-ibo-personal]');
const status=root?.querySelector('[data-personal-status]');
const output=root?.querySelector('[data-output]');
let focusedAgendaId=null;
let generation=0,authorized=false,editingTop=null,agendaPeriod=30,agendaRows=[],agendaFrom='',agendaTo='';
const protectedMain=document.querySelector('main');
function conceal(){if(protectedMain)protectedMain.style.setProperty('display','none','important');}
function rejectAccess(){if(!protectedMain)return;conceal();location.replace('./portal.html');}
function reveal(){if(protectedMain)protectedMain.style.removeProperty('display');}
conceal();
// Keep the approved welcome card above the modules. When a module opens,
// return its results to the original location below the dashboard.
if(root&&protectedMain){
 const header=protectedMain.querySelector('.member-header'),utility=protectedMain.querySelector('.member-utility'),dashboard=root.querySelector('.member-dashboard'),results=root.querySelector('.member-results,.legend-live');
 if(header&&utility){header.append(utility);header.classList.add('member-header-compact');}
 if(dashboard&&results){
  const anchor=document.createComment('personal results position');results.before(anchor);
  const welcome=()=>{dashboard.before(results);results.classList.add('personal-welcome');};
  welcome();
  root.addEventListener('click',e=>{const b=e.target.closest('[data-read]');if(!b||b.disabled||!root.contains(b))return;results.classList.remove('personal-welcome');anchor.after(results);},true);
  window.addEventListener('pagehide',welcome);
 }
}
const topForm=root?.querySelector('[data-top-form]');
let roleCatalog=[];
function drawRoles(selected=[]){const target=topForm?.querySelector('.top-role-options');if(!target)return;target.replaceChildren();const names=[...new Set([...roleCatalog.filter(x=>x.active).map(x=>x.name),...selected])];for(const name of names){const l=document.createElement('label'),i=document.createElement('input'),t=document.createElement('span');i.type='checkbox';i.name='servedRoles';i.value=name;i.checked=selected.includes(name);i.disabled=!authorized;t.textContent=name;l.append(i,t);target.append(l);}}
async function refreshRoles(selected=[]){const g=generation;const result=await client.rpc('ibo_legend_role_list');if(g!==generation||!authorized)return;if(result.error||!Array.isArray(result.data))throw Error();roleCatalog=result.data;drawRoles(selected);}
function resetTop(){editingTop=null;if(topForm){topForm.reset();topForm.querySelector('h3').textContent='Registrar TOP servido';topForm.querySelector('[type=submit]').textContent='Salvar TOP';}}
const labels={profile_status:'Situação',title:'Título',body:'Conteúdo',starts_at:'Início',ends_at:'Término',location:'Local',full_name:'Nome',member_id:'Cadastro',birth_date:'Nascimento',phone:'Telefone',email:'E-mail',cell_name:'Célula',ministry:'Ministério',estado_civil:'Estado civil',discipulador:'Discipulador',address_display:'Endereço residencial',lgnd_number:'Nº LGND',top:'TOP',top_date:'Data inicial',top_end_date:'Data final',served_roles:'Funções servidas',track:'Track',city:'Cidade',uf:'UF',country:'País',day:'Dia',month:'Mês',direction:'Vínculo',kind:'Tipo',created_at:'Recebida em',read_at:'Lida em'};
function formatMemberPhone(value){const d=String(value??'').replace(/\D/g,'');return d.length===11?'('+d.slice(0,2)+') '+d.slice(2,7)+'-'+d.slice(7):d.length===10?'('+d.slice(0,2)+') '+d.slice(2,6)+'-'+d.slice(6):String(value||'Não informado');}
const month=()=>Number(new Intl.DateTimeFormat('en-US',{month:'numeric',timeZone:'America/Sao_Paulo'}).format(new Date()));
const audience=document.body.classList.contains('legend-page')?'legend':'church';
const readers={discipleship:()=>readers.member(),events:()=>api.content(audience,'event'),announcements:()=>api.content(audience,'announcement'),devotionals:()=>api.content(audience,'devotional'),member:async()=>{const before=await client.auth.getUser();if(before.error||!before.data?.user?.id)throw Error('Sessão inválida');const rows=await api.member();if(!Array.isArray(rows)||rows.length!==1)return rows;const snap=await client.rpc('ibo_member_edit_snapshot');const after=await client.auth.getUser();if(after.error||after.data?.user?.id!==before.data.user.id)throw Error('Sessão alterada');if(snap.error||!snap.data?.updated_at)throw Error('Cadastro indisponível');const d=snap.data;const street=[d.endereco,d.endereco_numero].filter(Boolean).join(', ');const city=[d.endereco_cidade,d.endereco_uf].filter(Boolean).join(' - ');return [{...rows[0],estado_civil:d.estado_civil,discipulador:d.discipulador||'Não informado',address_display:[street,d.endereco_bairro,city,d.endereco_pais].filter(Boolean).join(' · ')||'Não informado'}];},legend:async()=>{const active=await api.legend();const before=await client.auth.getUser();if(before.error||!before.data?.user?.id)throw Error('Sessão inválida');const [pending,personal]=await Promise.all([client.rpc('ibo_my_legend_profile_request'),client.rpc('ibo_my_legend_personal')]);const after=await client.auth.getUser();if(pending.error||personal.error||after.error||after.data?.user?.id!==before.data.user.id)throw Error('Sessão inválida');return pending.data?[{...pending.data,profile_status:'Aguardando aprovação'}]:active.map(x=>({...x,...personal.data,profile_status:'Cadastro aprovado'}));},tops:()=>api.tops(),prayer:()=>audience==='legend'?api.legendPrayer():api.prayer(),memberBirthdays:()=>api.memberBirthdays(month()),legendBirthdays:()=>api.legendBirthdays(month()),notifications:()=>api.notifications()};
function clear(){generation++;agendaRows=[];output?.replaceChildren();}
const noticeNames={church_schedule:'Atualização da escala do seu departamento',church_training:'Novo treinamento do seu ministério',church_prayer_reminder:'Já orou por alguém hoje?',legend_prayer_reminder:'Já orou por alguém hoje?',admin_request:'Nova solicitação de acesso',admin_decision:'Atualização da solicitação',prayer_changed:'Atualização da Rede de Oração',church_news:'Novo comunicado da igreja',church_event:'Lembrete de culto ou evento',legend_news:'Novo comunicado dos Legendários',legend_event:'Lembrete de evento dos Legendários',personal:'Aviso pessoal',church_birthday:'Aniversariantes da igreja de hoje',legend_birthday:'Aniversariantes dos Legendários de hoje',church_devotional:'Novo devocional · Vida com Deus',legend_devotional:'Novo devocional dos Legendários'};
async function renderDiscipleship(profile){
 const g=generation;
 const card=document.createElement('section');card.className='member-card';
 card.style.cssText='display:grid;gap:14px;padding:0;border:0;background:transparent';
 const el=(tag,txt,css='')=>{const e=document.createElement(tag);if(txt!=null)e.textContent=txt;if(css)e.style.cssText=css;return e;};
 const body=el('div',null,'display:grid;gap:12px');card.append(body);output.append(card);
 const live=()=>g===generation&&authorized&&card.isConnected;
 const panel=()=>el('section',null,'background:#183e4a;border:1px solid #326579;border-radius:14px;padding:14px;display:grid;gap:8px;min-width:0');
 const title=(txt)=>el('strong',txt,'font-size:15px;color:#f0f7fa');
 const line=(txt)=>el('p',txt,'margin:0;color:#b0cbd6;font-size:13px;line-height:1.5;overflow-wrap:anywhere');
 const mk=(label,run)=>{const b=el('button',label,'width:auto;max-width:100%;white-space:normal');b.type='button';b.className='action';b.onclick=async()=>{if(!live())return;b.disabled=true;try{await run();}catch{if(live()){const p=line('Não foi possível concluir. Tente novamente.');p.setAttribute('role','alert');b.after(p);b.disabled=false;}}};return b;};
 const rpc=async(name,args)=>{const r=await client.rpc(name,args);if(r.error||r.data!==true)throw Error();};
 let drawVersion=0;
 async function draw(){
  const v=++drawVersion;
  const {data,error}=await client.rpc('ibo_discipleship_overview');
  if(!live()||v!==drawVersion)return;
  body.replaceChildren();
  if(error||!data){body.append(line('Não foi possível carregar o discipulado.'),mk('Tentar novamente',draw));return;}
  const intro=el('div',null,'display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap');
  intro.append(line('Crescendo juntos na fé.'),mk('Atualizar',async()=>{if(live())await load('discipleship');}));body.append(intro);
  const mentor=panel();mentor.append(title('Meu discipulador'),el('strong',profile.discipulador||'Não informado','font-size:19px;overflow-wrap:anywhere;color:#fff'));body.append(mentor);
  const list=data.disciples||[],accepted=list.filter(d=>d.status==='accepted'),pending=list.filter(d=>d.status==='pending');
  const grid=el('div',null,'display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,150px),1fr));gap:10px');
  function counter(label,items,empty,pendingList){
   const p=panel(),details=el('details'),summary=el('summary',null,'cursor:pointer;list-style:none;display:grid;gap:6px');
   summary.append(el('span',String(items.length),'font-size:28px;font-weight:700;color:#fff'),title(label),line('Ver detalhes'));details.append(summary);
   if(!items.length)details.append(line(empty));
   for(const d of items){const row=el('div',null,'border-top:1px solid #326579;padding-top:8px;margin-top:8px;display:grid;gap:6px');row.append(line(d.nome+(pendingList?' (aguardando confirmação)':' (confirmado)')));if(pendingList)row.append(mk('Cancelar indicação',async()=>{await rpc('ibo_discipleship_cancel',{p_request:d.request_id});await draw();}));details.append(row);}
   p.append(details);return p;
  }
  grid.append(counter('Meus discípulos',accepted,'Nenhum discípulo confirmado ainda.',false),counter('Aguardando confirmação',pending,'Nenhuma indicação pendente.',true));body.append(grid);
  const search=panel(),lab=el('label','Indicar discípulo(a)','display:grid;gap:8px;font-weight:600'),inp=el('input');inp.type='search';inp.maxLength=80;inp.placeholder='Buscar membro pelo nome...';lab.append(inp);
  const res=el('div',null,'display:grid;gap:8px');let timer,searchVersion=0;
  inp.addEventListener('input',()=>{clearTimeout(timer);const sv=++searchVersion;const q=inp.value.trim();res.replaceChildren();if(q.length<3)return;timer=setTimeout(async()=>{const r=await client.rpc('ibo_discipleship_search',{q});if(!live()||sv!==searchVersion||!inp.isConnected)return;if(r.error||!Array.isArray(r.data)){res.append(line('Não foi possível buscar.'));return;}if(!r.data.length){res.append(line('Nenhum membro encontrado.'));return;}for(const m of r.data)res.append(mk('Indicar '+m.nome,async()=>{await rpc('ibo_discipleship_request',{p_member:m.id});await draw();}));},300);});
  search.append(lab,line('Digite ao menos 3 letras. O membro indicado precisa confirmar.'),res);body.append(search);
  const invites=panel();invites.append(title('Solicitações recebidas · '+(data.invites||[]).length));
  if(!(data.invites||[]).length)invites.append(line('Nenhuma solicitação recebida.'));
  for(const inv of data.invites||[]){const row=el('div',null,'display:grid;gap:8px;border-top:1px solid #326579;padding-top:8px');row.append(line(inv.nome+' indicou você como discípulo(a). Confirma?'));const actions=el('div',null,'display:flex;flex-wrap:wrap;gap:8px');actions.append(mk('Confirmar',async()=>{await rpc('ibo_discipleship_answer',{p_request:inv.request_id,p_accept:true});if(live())await load('discipleship');}),mk('Recusar',async()=>{await rpc('ibo_discipleship_answer',{p_request:inv.request_id,p_accept:false});await draw();}));row.append(actions);invites.append(row);}
  body.append(invites);
 }
 await draw();
}
function render(rows,key,filtered=false){
 if(!Array.isArray(rows))throw Error('Resposta inválida');
 output.replaceChildren();
 if(key==='notifications'){renderNotifications(rows);return;}
 if(key==='events'&&!filtered){agendaRows=rows;renderAgenda();return;}
 if(key==='tops'){renderTopList(sortServedTops(rows));return;}
 if(key==='prayer'){renderPrayer(rows);return;}
 if(key==='devotionals'){renderDevotionals(rows);return;}
 if(key==='discipleship'){if(rows.length!==1){output.append(document.createTextNode('Vincule seu cadastro de membro para acessar o discipulado.'));return;}return renderDiscipleship(rows[0]);}
 if(key==='legend'){for(const row of rows)renderLegendProfile(row);return;}
 if(key==='member'&&rows.length===0){
 const link=document.createElement('a');link.className='action';link.href='./solicitar-acesso.html';link.textContent='Vincular meu cadastro';const want=document.createElement('a');want.className='action';want.href='./membro.html?tipo=desejo';want.textContent='Desejo me tornar membro(a)';output.append(link,want);return;
 }
 if(key==='member'&&rows.length===1){
  const edit=document.createElement('button');edit.type='button';edit.className='action';edit.textContent='Editar meu perfil';output.append(edit);
  edit.onclick=async()=>{if(!authorized)return;const g=generation;edit.disabled=true;try{
   const {data,error}=await client.rpc('ibo_member_edit_snapshot');if(g!==generation||!authorized)return;if(error||!data?.updated_at)throw Error();
   const form=document.createElement('form');form.className='member-card';const fields=[['telefone','Telefone / WhatsApp',20],['estado_civil','Estado civil',80],['endereco','Rua / endereço',200],['endereco_numero','Número',20],['endereco_bairro','Bairro',120],['endereco_cidade','Cidade',120],['endereco_uf','Estado',30],['endereco_pais','País',120]];
   for(const [name,label,max] of fields){const l=document.createElement('label'),i=document.createElement('input');l.textContent=label;i.name=name;i.maxLength=max;i.value=data[name]??'';if(name==='telefone'){i.type='tel';i.inputMode='tel';i.maxLength=15;i.value=formatMemberPhone(data[name]||'')==='Não informado'?'':formatMemberPhone(data[name]);i.addEventListener('input',()=>{const d=i.value.replace(/\D/g,'').slice(0,11);i.value=d.length<=2?d:d.length<=7?'('+d.slice(0,2)+') '+d.slice(2):'('+d.slice(0,2)+') '+d.slice(2,d.length===11?7:6)+'-'+d.slice(d.length===11?7:6);});}l.append(i);form.append(l);}
   const save=document.createElement('button');save.type='submit';save.className='action';save.textContent='Salvar alterações';const cancel=document.createElement('button');cancel.type='button';cancel.textContent='Cancelar';cancel.onclick=()=>{form.remove();edit.disabled=false;};const msg=document.createElement('p');msg.setAttribute('role','status');form.append(save,cancel,msg);edit.after(form);
   form.onsubmit=async e=>{e.preventDefault();if(!authorized||g!==generation)return;save.disabled=true;msg.textContent='Salvando...';try{const fields=Object.fromEntries(new FormData(form));const result=await client.rpc('ibo_member_edit_save',{p_version:data.updated_at,p_fields:fields});if(g!==generation||!authorized)return;if(result.error||result.data!==true)throw Error();await load('member');status.textContent='Perfil atualizado com sucesso.';}catch{if(g===generation)msg.textContent='Não foi possível salvar. Confira os dados ou reabra o perfil para atualizar.';}finally{save.disabled=false;}};
  }catch{if(g===generation){status.textContent='Não foi possível abrir a edição do perfil.';edit.disabled=false;}}};
 }
 if(key==='memberBirthdays'||key==='legendBirthdays'){
  const g=generation,zone='America/Sao_Paulo';
  const today=()=>{const p=Object.fromEntries(new Intl.DateTimeFormat('en-US',{timeZone:zone,year:'numeric',month:'numeric',day:'numeric'}).formatToParts(new Date()).map(x=>[x.type,x.value]));return {year:Number(p.year),month:Number(p.month),day:Number(p.day)};};
  const initial=today();let selected=new Date(Date.UTC(initial.year,initial.month-1,1)),request=0;
  const make=(tag,txt,css='')=>{const n=document.createElement(tag);if(txt!=null)n.textContent=txt;if(css)n.style.cssText=css;return n;};
  const panel=make('section',null,'display:grid;gap:10px;min-width:0');
  const live=()=>g===generation&&authorized&&panel.isConnected;
  const nav=make('div',null,'display:flex;align-items:center;justify-content:center;gap:12px;flex-wrap:wrap;padding:2px 0 8px;border-bottom:1px solid #326579');
  const heading=make('strong',null,'text-align:center;color:#f0f7fa;font-size:15px;min-width:140px');
  const button=(txt,label,fn)=>{const b=make('button',txt,'min-height:40px;min-width:40px;padding:4px 8px;border:0;border-radius:8px;background:transparent;color:#ff973b;cursor:pointer;font-size:24px;line-height:1');b.type='button';b.setAttribute('aria-label',label);b.onclick=fn;return b;};
  const prev=button('‹','Mês anterior',()=>move(-1)),next=button('›','Próximo mês',()=>move(1));
  const reset=button('Voltar ao mês atual','Voltar ao mês atual',()=>{if(!live())return;const t=today();selected=new Date(Date.UTC(t.year,t.month-1,1));refresh();});reset.style.fontSize='13px';reset.style.justifySelf='center';
  const list=make('div',null,'display:grid;gap:12px');list.setAttribute('aria-live','polite');
  nav.append(prev,heading,next);panel.append(nav,reset,list);output.append(panel);
  function labelMonth(){const label=new Intl.DateTimeFormat('pt-BR',{month:'long',year:'numeric',timeZone:'UTC'}).format(selected);heading.textContent=label.charAt(0).toUpperCase()+label.slice(1);const t=today();reset.hidden=selected.getUTCFullYear()===t.year&&selected.getUTCMonth()+1===t.month;reset.style.display=reset.hidden?'none':'';}
  function move(delta){if(!live())return;selected=new Date(Date.UTC(selected.getUTCFullYear(),selected.getUTCMonth()+delta,1));refresh();}
  async function refresh(){const id=++request;labelMonth();list.replaceChildren(make('p','Consultando...'));try{const m=selected.getUTCMonth()+1;const data=await (key==='memberBirthdays'?api.memberBirthdays(m):api.legendBirthdays(m));if(!live()||id!==request)return;if(!Array.isArray(data))throw Error('Resposta inválida');draw(data);}catch{if(live()&&id===request){list.replaceChildren(make('p','Não foi possível consultar este mês.'));const retry=button('Tentar novamente','Tentar novamente',refresh);retry.style.fontSize='13px';list.append(retry);}}}
  function draw(data){labelMonth();list.replaceChildren();const t=today(),now=Date.UTC(t.year,t.month-1,t.day),year=selected.getUTCFullYear(),m=selected.getUTCMonth();
   const groups=[{title:'Já comemorados',items:[]},{title:'Hoje',items:[]},{title:'Próximos aniversários',items:[]}];
   for(const row of [...data].sort((a,b)=>Number(a.day)-Number(b.day)||String(a.full_name).localeCompare(String(b.full_name),'pt-BR'))){const d=Number(row.day);if(!Number.isInteger(d)||d<1||d>31)continue;const date=Date.UTC(year,m,Math.min(d,new Date(Date.UTC(year,m+1,0)).getUTCDate()));const days=Math.round((date-now)/86400000);groups[days<0?0:days===0?1:2].items.push({row,days});}
   if(!groups.some(x=>x.items.length)){list.append(make('p','Nenhum aniversariante neste mês.'));return;}
   for(const [i,group] of groups.entries()){
    if(!group.items.length)continue;
    const section=make('section',null,'display:grid;gap:4px;min-width:0');
    const header=make('div',null,'display:flex;align-items:center;justify-content:space-between;gap:8px;padding:5px 0');
    header.append(make('h3',group.title,'font-size:14px;margin:0;color:'+(i===0?'#b0cbd6':'#ff973b')),make('span',group.items.length+(group.items.length===1?' pessoa':' pessoas'),'font-size:12px;color:#b0cbd6'));
    section.append(header);
    const ul=make('ul',null,'list-style:none;margin:0;padding:0;display:grid;gap:0');
    for(const {row,days} of group.items){
     const li=make('li',null,'display:flex;align-items:center;gap:10px;margin:0;padding:6px 2px;border:0;border-bottom:1px solid #326579;border-radius:0;background:'+(i===1?'#ff973b12':'transparent'));
     const day=make('span',String(row.day).padStart(2,'0'),'flex:none;width:36px;height:36px;display:grid;place-items:center;border-radius:7px;background:'+(i===1?'#ea580c':'#254b58')+';color:'+(i===0?'#b0cbd6':i===1?'#fff':'#ff973b')+';font-weight:700;font-size:15px');
     const info=make('div',null,'flex:1;min-width:0;overflow-wrap:anywhere');
     info.append(make('strong',String(row.full_name??''),'display:block;font-size:14px;font-weight:'+(i===0?'500':'600')+';color:'+(i===0?'#b0cbd6':'#f0f7fa')));
     if(i!==0)info.append(make('small',i===1?'Parabéns pelo seu dia!':days===1?'Amanhã':'Em '+days+' dias','display:block;color:'+(i===1?'#ff973b':'#b0cbd6')+';font-size:12px'));
     const icon=make('span',i===0?'✓':'♧','flex:none;font-size:18px;color:'+(i===0?'#91acb5':'#ff973b'));
     if(i!==0){icon.textContent='';const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');svg.setAttribute('viewBox','0 0 24 24');svg.setAttribute('width','18');svg.setAttribute('height','18');svg.setAttribute('fill','none');svg.setAttribute('stroke','currentColor');svg.setAttribute('stroke-width','1.7');svg.setAttribute('stroke-linecap','round');svg.setAttribute('stroke-linejoin','round');const path=document.createElementNS('http://www.w3.org/2000/svg','path');path.setAttribute('d','M4 14h16v7H4zM3 21h18M7 14v-4m5 4v-4m5 4v-4M7 6v1m5-2v2m5-1v1M4 17q4 3 8 0t8 0');svg.append(path);icon.append(svg);}
     icon.setAttribute('aria-hidden','true');li.append(day,info,icon);ul.append(li);
    }
    section.append(ul);list.append(section);
   }
  }
  draw(rows);return;
 }

 for(const row of rows){
  const item=document.createElement('dl');if(key==='member')item.className='member-profile-grid';
  for(const [key,label] of Object.entries(labels)){
   if(!(key in row))continue;
   const dt=document.createElement('dt');dt.textContent=label;
   const dd=document.createElement('dd');dd.textContent=key==='phone'?formatMemberPhone(row[key]):key==='kind'&&noticeNames[row[key]]?noticeNames[row[key]]:typeof row[key]==='string' && /^\d{4}-\d{2}-\d{2}$/.test(row[key]) ? row[key].split('-').reverse().join('/') : typeof row[key]==='string' && ['starts_at','ends_at','created_at','read_at'].includes(key) && Number.isFinite(Date.parse(row[key])) ? new Intl.DateTimeFormat('pt-BR',{dateStyle:'short',timeStyle:'short',timeZone:'America/Sao_Paulo'}).format(new Date(row[key])) : Array.isArray(row[key])?(row[key].join(', ')||'Não informado'):String(row[key]??'—');
   if(item.classList.contains('member-profile-grid')){if(key==='member_id')continue;const field=document.createElement('div');if(label==='Nome'||label==='E-mail'||key==='address_display')field.className='profile-wide';field.append(dt,dd);item.append(field);}else item.append(dt,dd);
  }
  if(row.kind==='event' && (row.registration_open===true||row.registered===true)){
   const button=document.createElement('button');button.type='button';button.textContent=row.registered?'Cancelar inscrição':'Inscrever-me';
   button.addEventListener('click',()=>mutate(button,()=>api.registerEvent(row.id,row.registered===true),'events'));
   item.append(button);
  }
  if(key==='notifications'){
   const targets={church_schedule:['church','departments','Ver departamentos e escalas'],church_training:['church','departments','Ver treinamentos'],church_prayer_reminder:['church','prayer','Abrir Rede de Oração'],legend_prayer_reminder:['legend','prayer','Abrir Rede de Oração'],church_event:['church','events','Abrir agenda'],legend_event:['legend','events','Abrir agenda'],church_news:['church','announcements','Ver comunicados'],legend_news:['legend','announcements','Ver comunicados'],church_devotional:['church','devotionals','Ler devocionais'],legend_devotional:['legend','devotionals','Ler devocionais'],church_birthday:['church','memberBirthdays','Ver aniversariantes'],legend_birthday:['legend','legendBirthdays','Ver aniversariantes'],prayer_changed:['church','prayer','Abrir Rede de Oração']};
   const target=targets[row.kind];
   if(target){
    const open=document.createElement('button');open.type='button';open.textContent=target[2];
    open.onclick=async()=>{if(!authorized)return;const g=generation;open.disabled=true;try{if(!row.read_at){await api.readNotification(row.id);if(g!==generation||!authorized)return;}if(target[0]!==audience){location.assign((target[0]==='legend'?'./area-legendario.html':'./area-membro.html')+'?section='+encodeURIComponent(target[1]));return;}const b=root.querySelector('[data-read="'+target[1]+'"]');if(b&&!b.disabled){b.click();}else{await load(target[1]);const h=welcomeTitle();if(h)h.textContent=target[2];}}catch{if(g===generation)status.textContent='Não foi possível abrir o conteúdo. Tente novamente.';}finally{if(open.isConnected)open.disabled=false;}};
    item.append(open);
   }
  }
  if('read_at' in row && !row.read_at){
   const button=document.createElement('button');button.type='button';button.textContent='Marcar como lida';
   button.addEventListener('click',()=>mutate(button,()=>api.readNotification(row.id),'notifications'));item.append(button);
  }
  output.append(item);
 }
}


async function manageNotes(action,id=null){const before=await client.auth.getUser();if(!before.data?.user?.id||before.error)throw Error();const result=await client.rpc('ibo_manage_my_notifications',{p_action:action,p_id:id});const after=await client.auth.getUser();if(result.error||result.data!==true||after.error||after.data?.user?.id!==before.data.user.id)throw Error();return true;}
function renderNotifications(rows){
 const make=(tag,text,cls)=>{const n=document.createElement(tag);if(text)n.textContent=text;if(cls)n.className=cls;return n;};
 const action=(text,fn,cls)=>{const b=make('button',text,cls);b.type='button';b.onclick=()=>fn(b);return b;};
 const toolbar=make('div','','notification-toolbar');const unread=rows.filter(n=>!n.read_at).length;toolbar.append(make('span',unread+' não lida'+(unread===1?'':'s'),'notification-count'));
 const read=action('✓ Marcar todas como lidas',b=>mutate(b,()=>manageNotes('read_all'),'notifications'));read.disabled=!unread;
 const clearAll=action('Limpar',b=>{if(confirm('Limpar todas as suas notificações? Os comunicados e eventos serão mantidos.'))mutate(b,()=>manageNotes('clear_all'),'notifications');});clearAll.disabled=!rows.length;toolbar.append(read,clearAll);output.append(toolbar);
 if(!rows.length){output.append(make('p','Nenhuma notificação por aqui.'));return;}
 for(const row of rows){
 const item=make('article','','notification-card'+(!row.read_at?' unread':''));const head=make('div','','notification-head');const symbol=make('span',row.kind?.includes('event')?'▣':'◉','notification-symbol');symbol.setAttribute('aria-hidden','true');const body=make('div','','notification-copy');body.append(make('strong',noticeNames[row.kind]||'Notificação'),make('small',Number.isFinite(Date.parse(row.created_at))?new Intl.DateTimeFormat('pt-BR',{dateStyle:'short',timeStyle:'short',timeZone:'America/Sao_Paulo'}).format(new Date(row.created_at)):'—'));
 const del=action('',b=>mutate(b,()=>manageNotes('dismiss',row.id),'notifications'),'notification-delete');del.setAttribute('aria-label','Excluir notificação');del.title='Excluir notificação';del.innerHTML='<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 6h18M8 6V3h8v3M5 6l1 15h12l1-15M10 10v7m4-7v7"/></svg>';head.append(symbol,body,del);item.append(head);const actions=make('div','','notification-actions');
    const targets={church_prayer_reminder:['church','prayer','Abrir Rede de Oração'],legend_prayer_reminder:['legend','prayer','Abrir Rede de Oração'],church_event:['church','events','Abrir agenda'],legend_event:['legend','events','Abrir agenda'],church_news:['church','announcements','Ver comunicados'],legend_news:['legend','announcements','Ver comunicados'],church_devotional:['church','devotionals','Ler devocionais'],legend_devotional:['legend','devotionals','Ler devocionais'],church_birthday:['church','memberBirthdays','Ver aniversariantes'],legend_birthday:['legend','legendBirthdays','Ver aniversariantes'],prayer_changed:['church','prayer','Abrir Rede de Oração']};
   const target=targets[row.kind];
   if(target){
    const open=document.createElement('button');open.type='button';open.textContent=target[2];
    open.onclick=async()=>{if(!authorized)return;const g=generation;open.disabled=true;try{if(!row.read_at){await api.readNotification(row.id);if(g!==generation||!authorized)return;const fresh=await api.notifications();if(g!==generation||!authorized)return;notificationBadge(fresh.filter(n=>!n.read_at).length);}if(target[0]!==audience){location.assign((target[0]==='legend'?'./area-legendario.html':'./area-membro.html')+'?section='+encodeURIComponent(target[1]));return;}const b=root.querySelector('[data-read="'+target[1]+'"]');if(b&&!b.disabled){b.click();}else{await load(target[1]);const h=welcomeTitle();if(h)h.textContent=target[2];}}catch{if(g===generation)status.textContent='Não foi possível abrir o conteúdo. Tente novamente.';}finally{if(open.isConnected)open.disabled=false;}};
    actions.append(open);
   }
 if(!row.read_at)actions.append(action('Marcar como lida',b=>mutate(b,()=>api.readNotification(row.id),'notifications')));else actions.append(make('small','✓ Lida'));item.append(actions);output.append(item);
 }
}

function renderDevotionals(rows){
 const container=document.createElement('section');container.className='devotional-feed';
 const sorted=[...rows].sort((a,b)=>(Date.parse(b.published_at)||0)-(Date.parse(a.published_at)||0));
 const intro=document.createElement('p');intro.textContent=sorted.length?'Um momento para refletir na Palavra e fortalecer sua caminhada com Deus.':'Nenhum devocional publicado por enquanto.';container.append(intro);
 for(const [i,row] of sorted.entries()){
  const card=document.createElement('article');card.className='devotional-card';
  const meta=document.createElement('p');meta.className='devotional-meta';meta.textContent=(i===0?'Devocional mais recente':'Devocional')+(Number.isFinite(Date.parse(row.published_at))?' · '+new Intl.DateTimeFormat('pt-BR',{dateStyle:'long',timeZone:'America/Sao_Paulo'}).format(new Date(row.published_at)):'');
  const heading=document.createElement('h3');heading.textContent=row.title||'Devocional';
  const body=document.createElement('p');body.className='devotional-body';body.textContent=row.body||'';
  const toggle=document.createElement('button');toggle.type='button';toggle.className='devotional-toggle';
  const setOpen=open=>{body.hidden=!open;toggle.textContent=open?'Recolher':'Ler devocional';toggle.setAttribute('aria-expanded',String(open));};
  toggle.addEventListener('click',()=>setOpen(body.hidden));setOpen(i===0);
  card.append(meta,heading,body,toggle);container.append(card);
 }
 output.append(container);
}

const agendaDateFmt=new Intl.DateTimeFormat('en-CA',{timeZone:'America/Sao_Paulo',year:'numeric',month:'2-digit',day:'2-digit'});
function agendaDate(v){const p=Object.fromEntries(agendaDateFmt.formatToParts(new Date(v)).map(x=>[x.type,x.value]));return p.year+'-'+p.month+'-'+p.day;}
function agendaTime(v){return new Intl.DateTimeFormat('pt-BR',{timeZone:'America/Sao_Paulo',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).format(new Date(v)).replace(':','h');}
function agendaNode(tag,content,cls){const el=document.createElement(tag);if(content!=null)el.textContent=content;if(cls)el.className=cls;return el;}
function renderAgenda(){
 const focus=focusedAgendaId;focusedAgendaId=null;const selected=focus&&agendaRows.find(r=>String(r.id)===focus&&Number.isFinite(Date.parse(r.starts_at)));if(selected){agendaPeriod=0;agendaFrom=agendaDate(selected.starts_at);agendaTo=agendaFrom;}

 const today=agendaDate(new Date()),limit=new Date(today+'T12:00:00Z');
 if(agendaPeriod===365){const day=limit.getUTCDate();limit.setUTCDate(1);limit.setUTCFullYear(limit.getUTCFullYear()+1);const last=new Date(Date.UTC(limit.getUTCFullYear(),limit.getUTCMonth()+1,0)).getUTCDate();limit.setUTCDate(Math.min(day,last));}else limit.setUTCDate(limit.getUTCDate()+(agendaPeriod||30));
 const last=limit.toISOString().slice(0,10);
 const from=agendaPeriod===0?agendaFrom||today:today,to=agendaPeriod===0?agendaTo||last:last;
 const rows=agendaRows.filter(r=>Number.isFinite(Date.parse(r.starts_at))&&agendaDate(r.starts_at)>=from&&agendaDate(r.starts_at)<=to).sort((a,b)=>Date.parse(a.starts_at)-Date.parse(b.starts_at));
 output.replaceChildren();
 const nav=agendaNode('div',null,'agenda-period');nav.setAttribute('role','group');nav.setAttribute('aria-label','Período da agenda');
 for(const [days,label] of [[30,'30 dias'],[90,'90 dias'],[365,'Anual'],[0,'Personalizado']]){const b=agendaNode('button',label);b.type='button';b.setAttribute('aria-pressed',String(days===agendaPeriod));b.onclick=()=>{if(!authorized)return;agendaPeriod=days;renderAgenda();};nav.append(b);}
 output.append(nav);
 if(agendaPeriod===0){const form=agendaNode('form',null,'agenda-custom');for(const [name,label,value] of [['from','De',from],['to','Até',to]]){const l=agendaNode('label',label),i=document.createElement('input');i.type='date';i.name=name;i.value=value;i.min=today;i.required=true;l.append(i);form.append(l);}const b=agendaNode('button','Aplicar');b.type='submit';form.append(b);form.onsubmit=e=>{e.preventDefault();if(!authorized)return;const a=form.elements.from.value,z=form.elements.to.value;if(a>z){form.elements.to.setCustomValidity('A data final deve ser posterior à inicial.');form.elements.to.reportValidity();return;}agendaFrom=a;agendaTo=z;renderAgenda();};form.oninput=()=>form.elements.to.setCustomValidity('');output.append(form);}
 const info=agendaNode('p',rows.length?rows.length+(rows.length===1?' evento no período':' eventos no período'):'Nenhum evento neste período.','agenda-count');output.append(info);
 let previous='',group;
 for(const row of rows){
 const d=new Date(row.starts_at),key=agendaDate(d).slice(0,7);
 if(key!==previous){previous=key;group=agendaNode('section',null,'agenda-month');const label=new Intl.DateTimeFormat('pt-BR',{timeZone:'America/Sao_Paulo',month:'long',year:'numeric'}).format(d);group.append(agendaNode('h3',label,'agenda-month-heading'));output.append(group);}
 const card=agendaNode('article',null,'agenda-event'),badge=agendaNode('div',null,'agenda-date');
 badge.append(agendaNode('span',new Intl.DateTimeFormat('pt-BR',{timeZone:'America/Sao_Paulo',weekday:'short'}).format(d).replace('.','').toUpperCase()),agendaNode('strong',agendaDate(d).slice(-2)));
 const detail=agendaNode('div',null,'agenda-detail');detail.append(agendaNode('h4',row.title||'Evento'),agendaNode('p',agendaTime(row.starts_at)+(row.ends_at&&Number.isFinite(Date.parse(row.ends_at))?' às '+agendaTime(row.ends_at):''),'agenda-time'));
 if(row.location?.trim())detail.append(agendaNode('p',row.location,'agenda-location'));
 if(row.body?.trim())detail.append(agendaNode('p',row.body,'agenda-description'));
 if(row.registration_open===true||row.registered===true){const b=agendaNode('button',row.registered?'Cancelar inscrição':'Inscrever-me');b.type='button';b.onclick=()=>mutate(b,()=>api.registerEvent(row.id,row.registered===true),'events');detail.append(b);}
 card.append(badge,detail);group.append(card);
 if(selected&&String(row.id)===focus){card.style.outline='2px solid #ff902e';card.tabIndex=-1;card.focus({preventScroll:true});card.scrollIntoView({block:'center',behavior:'auto'});}

 }
}
function renderPrayer(rows){
 const intro=document.createElement('p');intro.textContent='Uma igreja que cuida e ora uns pelos outros.';output.append(intro);
 const grid=document.createElement('div');grid.className='prayer-personal-grid';
 for(const [direction,label,description] of [['outgoing','Eu oro por','Lembre-se desta pessoa em suas orações diárias.'],['incoming','Quem ora por mim','Você também está sendo cuidado em oração.']]){
 const card=document.createElement('section');card.className='prayer-personal-card';const h=document.createElement('h3');h.textContent=label;const name=document.createElement('strong');name.textContent=rows.find(r=>r.direction===direction)?.full_name||'Vínculo ainda não disponível';const p=document.createElement('p');p.textContent=rows.some(r=>r.direction===direction)?description:'Aguarde a distribuição da Rede de Oração.';card.append(h,name,p);grid.append(card);}
 output.append(grid);const verse=document.createElement('p');verse.className='prayer-verse';verse.textContent='“Orai uns pelos outros.” — Tiago 5:16';output.append(verse);
}
function renderLegendProfile(row){
 const make=(tag,value,cls)=>{const n=document.createElement(tag);if(value!=null)n.textContent=value;if(cls)n.className=cls;return n;};
 const card=make('article',null,'legend-profile-card'),head=make('div',null,'legend-profile-head'),identity=make('div',null,'legend-profile-identity');
 identity.append(make('h3',row.full_name||'Legendário'));
 if(row.profile_status==='Aguardando aprovação')identity.append(make('p','Aguardando aprovação','legend-profile-pending'));
 const ids=make('p',null,'legend-profile-ids');ids.append(make('span','Nº LGND: '+(row.lgnd_number??'—')),make('span','TOP: '+(row.top??'—')));identity.append(ids);head.append(identity);card.append(head);
 const detail=make('div',null,'legend-profile-details');const fmt=v=>v&&/^\d{4}-\d{2}-\d{2}$/.test(v)?v.split('-').reverse().join('/'):v;
 for(const [key,label] of [['top_date','Período do TOP'],['track','Track'],['city','Cidade'],['uf','UF'],['country','País'],['birth_date','Nascimento'],['marital_status','Estado civil'],['phone','Telefone'],['postal_code','CEP'],['street','Rua'],['house_number','Número'],['address_complement','Complemento'],['neighborhood','Bairro'],['residential_city','Cidade residencial'],['residential_uf','Estado residencial']]){if(!(key in row))continue;const field=make('div',null,'legend-profile-field');field.append(make('small',label),make('strong',String(key==='top_date'?(fmt(row.top_date)??'—')+' a '+(fmt(row.top_end_date)??'término não informado'):(fmt(row[key])??'—'))));detail.append(field);}card.append(detail);output.append(card);
}

function renderTopList(rows){
 const count=document.createElement('p');count.className='top-history-count';count.textContent=rows.length+' '+(rows.length===1?'TOP servido':'TOPs servidos');output.append(count);
 const list=document.createElement('div');list.className='top-history-list';output.append(list);
 const nav=document.createElement('div');nav.className='top-history-pagination';output.append(nav);
 const size=10;let visible=0;
 function draw(){const next=Math.min(visible+size,rows.length);for(const row of rows.slice(visible,next))renderTop(row,list);visible=next;nav.replaceChildren();if(visible>=rows.length)return;const more=document.createElement('button'),label=document.createElement('span');more.type='button';more.textContent='Mostrar mais';label.textContent=visible+' de '+rows.length+' TOPs';more.onclick=draw;nav.append(label,more);}
 draw();
}
function renderTop(row,list){
 const make=(tag,value,cls)=>{const n=document.createElement(tag);if(value!=null)n.textContent=value;if(cls)n.className=cls;return n;};
 const fmt=v=>v?String(v).split('-').reverse().join('/'):'Não informado';
 const card=make('article',null,'top-history-card');
 const head=make('div',null,'top-history-heading');head.append(make('span','TOP '+row.top,'top-history-number'));const detail=make('div',null,'top-history-detail');detail.append(make('h3',row.track),make('p',[row.city,row.uf,row.country].filter(Boolean).join(' · ')));card.append(head,detail,make('p',fmt(row.top_date)+(row.top_end_date&&row.top_end_date!==row.top_date?' — '+fmt(row.top_end_date):''),'top-history-period'));
 const roles=make('div',null,'top-history-roles');for(const role of row.served_roles||[])roles.append(make('span',role));if(!row.served_roles?.length)roles.append(make('small','Funções não informadas'));card.append(roles);
 const actions=make('div',null,'top-history-actions');
 const edit=make('button','Editar');edit.type='button';edit.onclick=()=>{if(!authorized||!topForm)return;resetTop();editingTop=row.id;for(const [k,v] of Object.entries({top:row.top,date:row.top_date,endDate:row.top_end_date,track:row.track,city:row.city,uf:row.uf,country:row.country})){topForm.elements.namedItem(k).value=v??'';}drawRoles(row.served_roles||[]);refreshRoles(row.served_roles||[]).catch(()=>{});topForm.querySelector('h3').textContent='Editar TOP servido';topForm.querySelector('[type=submit]').textContent='Salvar alterações';topForm.hidden=false;topForm.scrollIntoView({block:'start'});};
 const del=make('button','Excluir','top-delete');del.type='button';del.onclick=()=>{if(!authorized||!confirm('Excluir este TOP do seu histórico?'))return;resetTop();topForm.hidden=true;mutate(del,()=>api.deleteTop(row.id),'tops');};actions.append(edit,del);card.append(actions);list.append(card);
}

let pushGeneration=0;
async function setupPushControl(){
 const g=++pushGeneration,central=protectedMain?.querySelector('.member-communication');if(!central)return;
 central.querySelector('[data-push-control]')?.remove();
 protectedMain.querySelector('[data-push-welcome]')?.remove();
 const wrap=document.createElement('div');wrap.dataset.pushControl='';wrap.style.cssText='margin-top:12px;display:grid;gap:6px';
 const b=document.createElement('button');b.type='button';b.className='notification-switch';b.setAttribute('role','switch');b.setAttribute('aria-label','Notificações no celular');b.setAttribute('aria-checked','false');b.textContent='Notificações no celular';b.disabled=true;
 const msg=document.createElement('small');msg.setAttribute('role','status');wrap.append(b,msg);central.append(wrap);
 if(!supportsPush()){msg.textContent='No iPhone, abra o aplicativo instalado na Tela de Início.';return;}
 const result=await client.rpc('ibo_push_public_key');if(g!==pushGeneration||!authorized)return;
 if(result.error||!result.data){msg.textContent='Serviço de notificações indisponível.';return;}
 let active=await pushEnabled();if(active){try{active=(await devicePushStatus(client)).registered===true;}catch{active=false;}}if(g!==pushGeneration||!authorized)return;
 const diagnostic=document.createElement('button');diagnostic.type='button';diagnostic.className='action secondary';diagnostic.textContent='Testar minhas notificações';const repair=document.createElement('button');repair.type='button';repair.className='action secondary';repair.textContent='Restabelecer conexão de notificações';const detail=document.createElement('small');detail.setAttribute('role','status');wrap.append(detail,diagnostic,repair);let testBusy=false;const checkDevice=async(test=false)=>{if(g!==pushGeneration||!authorized||testBusy)return;testBusy=true;diagnostic.disabled=true;try{const state=await devicePushStatus(client,test);if(g!==pushGeneration||!authorized)return;const labels={queued:'Teste na fila',reserved:'Enviando',sent:'Provedor aceitou o teste. Confira a tela do aparelho.',failed:'Falha no envio',expired:'Inscrição expirada. Restabeleça a conexão.'};detail.textContent='Permissão: '+Notification.permission+' · Dispositivo: '+(state.registered?'vinculado':'não vinculado')+(state.status?' · '+(labels[state.status]||state.status):'');if(test&&state.registered)detail.textContent+=' · Consulte novamente após o processamento.';}catch{detail.textContent='Não foi possível consultar o dispositivo.';}finally{testBusy=false;if(g===pushGeneration)diagnostic.disabled=false;}};diagnostic.onclick=()=>checkDevice(true);repair.onclick=async()=>{if(!authorized||g!==pushGeneration)return;repair.disabled=true;try{await enablePush(client,result.data);if(g!==pushGeneration||!authorized)return;active=true;sync();await checkDevice();}catch{detail.textContent='Não foi possível restabelecer. Verifique a permissão no aparelho.';}finally{repair.disabled=false;}};checkDevice();
 const welcome=document.createElement('section');welcome.dataset.pushWelcome='';welcome.className='member-card';welcome.style.cssText='margin:12px 0;padding:12px;display:grid;gap:8px';const intro=document.createElement('p');intro.textContent='Receba avisos de cultos e eventos mesmo com o aplicativo fechado.';const accept=document.createElement('button');accept.type='button';accept.className='action';accept.textContent='Permitir notificações';const later=document.createElement('button');later.type='button';later.className='action secondary';later.textContent='Agora não';welcome.append(intro,accept,later);const pref='ibo-push-optout';const optedOut=()=>{try{return localStorage.getItem(pref)==='1';}catch{return false;}};const remember=v=>{try{if(v)localStorage.setItem(pref,'1');else localStorage.removeItem(pref);}catch{}};const snoozed=()=>{try{return sessionStorage.getItem('ibo-push-later')==='1';}catch{return false;}};const sync=()=>{b.setAttribute('aria-checked',String(active));b.textContent='Notificações no celular';b.disabled=false;accept.disabled=false;if(active||optedOut()||snoozed())welcome.remove();};if(Notification.permission==='denied'){intro.textContent='As notificações estão bloqueadas neste aparelho. Para receber avisos, libere nos Ajustes do celular.';accept.remove();}sync();if(!active&&!optedOut()&&!snoozed()){const header=protectedMain.querySelector('.member-header');if(header)header.after(welcome);else protectedMain.prepend(welcome);}later.onclick=()=>{try{sessionStorage.setItem('ibo-push-later','1');}catch{}welcome.remove();};accept.onclick=()=>{accept.disabled=true;b.click();};
 b.onclick=async()=>{if(!authorized)return;b.disabled=true;try{if(active){await disablePush(client);active=false;remember(true);msg.textContent='Notificações desativadas neste dispositivo.';}else{await enablePush(client,result.data);active=true;remember(false);msg.textContent='Notificações ativadas neste dispositivo.';}}catch(e){msg.textContent='Não foi possível concluir. Confira a permissão de notificações nos Ajustes do celular e tente novamente.';intro.textContent=msg.textContent;}finally{if(g===pushGeneration&&authorized)sync();}};
}
let welcomeName='';
function welcomeTitle(){return protectedMain?.querySelector('#member-result-title,#legend-result-title');}
function setWelcomeName(){const h=welcomeTitle();if(h&&h.closest('.personal-welcome'))h.textContent=welcomeName?(audience==='legend'?'Bem-vindo, Legendário '+welcomeName+'!':'Bem-vindo, '+welcomeName+'!'):audience==='legend'?'Bem-vindo, Legendário':'Bem-vindo à IBO';}
async function offerMembership(current){
 if(!protectedMain||root.querySelector('[data-membership-offer]'))return;
 const rows=await api.member();
 if(current!==generation||!authorized||!Array.isArray(rows)||rows.length||root.querySelector('[data-membership-offer]'))return;
 const card=document.createElement('section');card.dataset.membershipOffer='';card.className='member-card';card.style.cssText='margin:12px 0;padding:12px;display:grid;gap:8px';
 const text=document.createElement('p');text.textContent='Sua conta ainda não está vinculada a um cadastro de membro da IBO.';
 const want=document.createElement('a');want.className='action';want.href='./membro.html?tipo=desejo';want.textContent='Desejo me tornar membro(a)';
 const have=document.createElement('a');have.className='action secondary';have.href='./solicitar-acesso.html';have.textContent='Já sou membro(a): vincular meu cadastro';
 card.append(text,want,have);
 const header=protectedMain.querySelector('.member-header');if(header)header.after(card);else protectedMain.prepend(card);
}
function notificationBadge(count){const bell=protectedMain?.querySelector('.member-bell');if(!bell)return;bell.style.position='relative';let badge=bell.querySelector('.ibo-unread-count');if(!badge){badge=document.createElement('span');badge.className='ibo-unread-count';badge.style.cssText='position:absolute;top:-5px;right:-5px;background:#ff902e;color:#181818;border-radius:999px;min-width:18px;height:18px;padding:0 3px;display:grid;place-items:center;font-size:11px;font-weight:700';bell.append(badge);}badge.textContent=count>99?'99+':String(count);badge.style.display=count>0?'grid':'none';bell.setAttribute('aria-label',count>0?'Notificações e comunicados: '+count+' não lidas':'Notificações e comunicados');}
async function refreshPersonalHeader(current){
 const [profile,notes,access,legacy]=await Promise.allSettled([audience==='legend'?api.legend():api.member(),api.notifications(),client.rpc('ibo_my_access_tier'),client.auth.getUser().then(({data})=>data?.user?.id?client.from('perfis').select('papel').eq('user_id',data.user.id).maybeSingle():null)]);
 if(current!==generation||!authorized)return;
 const row=profile.status==='fulfilled'?profile.value?.[0]:null;welcomeName=String(row?.full_name||row?.nome||'').trim().split(/\s+/)[0];setWelcomeName();
 if(notes.status==='fulfilled'&&Array.isArray(notes.value))notificationBadge(notes.value.filter(n=>!n.read_at).length);
 const tier=access.status==='fulfilled'&&!access.value.error?access.value.data:null;const role=legacy.status==='fulfilled'&&!legacy.value?.error?legacy.value?.data?.papel:null;
 const scopes=await client.rpc('ibo_my_leadership_scopes');
 if(current!==generation||!authorized)return;
 const hasLeadership=!scopes.error&&Array.isArray(scopes.data)&&scopes.data.some(s=>['lider','vice_lider_celula','lider_depto','vice_lider_depto'].includes(s.profile_code));
 const canManage=['general','admin'].includes(tier)||(tier==='common'&&(['secretaria','jornada','lider'].includes(role)||hasLeadership));
 for(const a of protectedMain?.querySelectorAll('.ibo-area-switch a[href="./index.html"]')||[])a.style.display=canManage?'':'none';
}
async function load(key){
 if(!authorized||(!readers[key]&&key!=='departments'))return;
 clear();const current=generation;status.textContent='Consultando...';
 try{if(key==='departments'){await renderTraining({client,output,status,live:()=>current===generation&&authorized});return;}const rows=await readers[key]();if(current!==generation)return;await render(rows,key);if(current!==generation||!authorized)return;if(key==='notifications')notificationBadge(rows.filter(n=>!n.read_at).length);status.textContent=key==='legend'&&rows[0]?.profile_status==='Aguardando aprovação'?'Seu cadastro foi salvo e está aguardando aprovação.':['notifications','memberBirthdays','legendBirthdays'].includes(key)?'':rows.length?'Tudo pronto.':key==='member'?'Seu acesso ainda não está vinculado a um cadastro ativo. Solicite a vinculação à Secretaria.':'Ainda não há informações por aqui.';}
 catch{if(current===generation){clear();status.textContent='Não foi possível consultar. Verifique sua sessão e autorização.';}}
}
async function mutate(button,action,key){
 const current=generation;button.disabled=true;
 try{const result=await action();if(result===false)throw Error('Operação não confirmada');if(current===generation)await load(key);}
 catch{if(current===generation){status.textContent=key==='events'?'Não foi possível alterar a inscrição. Confira as vagas e o prazo.':'Não foi possível concluir a operação. Tente novamente.';button.disabled=false;}}
}
if(root){
 const form=root.querySelector('[data-top-form]');
 if(form){form.addEventListener('ibo-new-top',()=>{resetTop();drawRoles();refreshRoles().catch(()=>{status.textContent='Não foi possível carregar as funções. Tente novamente.';});});form.querySelectorAll('input,button').forEach(x=>x.disabled=true);
 form.addEventListener('submit',async e=>{e.preventDefault();if(!authorized)return;const feedback=form.querySelector('[data-top-feedback]');const formData=new FormData(form);const data=Object.fromEntries(formData);data.servedRoles=formData.getAll('servedRoles');const button=form.querySelector('button');const current=generation;const say=message=>{if(feedback)feedback.textContent=message;else status.textContent=message;};if(!data.date||!data.endDate||data.endDate<data.date){say('Informe um período válido.');return;}if(!data.servedRoles.length){say('Selecione pelo menos uma função.');return;}button.disabled=true;say('Salvando...');try{const linked=await api.legend();if(current!==generation)return;if(!linked.length)throw Error('Vínculo ausente');const id=editingTop===null?await api.addTop(data):await api.editTop(editingTop,data);if(!id)throw Error('Sem confirmação');if(current!==generation)return;resetTop();form.hidden=true;await load('tops');status.textContent='TOP salvo com sucesso.';}catch{if(current===generation)say('Não foi possível salvar. Confira o vínculo, o período e se o TOP já foi cadastrado.');}finally{if(authorized)button.disabled=false;}});}

 root.addEventListener('ibo-legend-saved',()=>load('legend'));
 root.querySelectorAll('[data-read]').forEach(b=>{b.disabled=true;b.addEventListener('click',()=>{resetTop();if(b.dataset.read==='events')agendaPeriod=30;load(b.dataset.read);});});
 if(!enabled){status.textContent='Serviço indisponível. Recarregue a página.';rejectAccess();}
 if(client){async function check(){conceal();welcomeName='';notificationBadge(0);for(const a of protectedMain?.querySelectorAll('.ibo-area-switch a[href="./index.html"]')||[])a.style.display='none';clear();const current=generation;authorized=false;root.querySelectorAll('[data-read], [data-top-form] input, [data-top-form] button').forEach(x=>x.disabled=true);try{const {data,error}=await client.auth.getUser();if(current!==generation)return;authorized=!error&&!!data?.user?.id;if(!authorized&&protectedMain){rejectAccess();return;}let linked=false;if(authorized&&form){try{linked=(await api.legend()).length>0;}catch{linked=false;}if(current!==generation)return;}root.querySelectorAll('[data-read], [data-top-form] input, [data-top-form] button').forEach(x=>x.disabled=!authorized);if(form&&!linked)form.querySelectorAll('input,button').forEach(x=>x.disabled=true);if(authorized){reveal();setupPushControl().catch(()=>{});if(!form)offerMembership(current).catch(()=>{});refreshPersonalHeader(current).catch(()=>{});if(form)refreshRoles().catch(()=>{});}status.textContent=authorized?(form&&!linked?'Sua conta ainda não possui vínculo ativo de Legendário. Solicite a vinculação à Gestão.':'Escolha uma opção para continuar.'):'Entre pelo portal para acessar seus dados.';if(authorized){const params=new URLSearchParams(location.search),section=params.get('section')==='training'?'departments':params.get('section'),eventId=params.get('event');if(section==='events'&&eventId&&/^[1-9][0-9]{0,18}$/.test(eventId))focusedAgendaId=eventId;if(['events','announcements','devotionals','memberBirthdays','legendBirthdays','prayer','departments'].includes(section)){const url=new URL(location.href);url.searchParams.delete('section');url.searchParams.delete('event');history.replaceState(null,'',url);const b=root.querySelector('[data-read="'+section+'"]');if(b&&!b.disabled)b.click();else{const h=welcomeTitle();if(h)h.textContent=section==='devotionals'?'Vida com Deus':'Conteúdo';await load(section);}}}}catch{if(current===generation){status.textContent='Não foi possível validar a sessão.';rejectAccess();}}}client.auth.onAuthStateChange(event=>{if(event==='SIGNED_OUT'){rejectAccess();authorized=false;clear();root.querySelectorAll('[data-read], [data-top-form] input, [data-top-form] button').forEach(x=>x.disabled=true);status.textContent='Sessão encerrada.';}else if(event==='SIGNED_IN'||event==='INITIAL_SESSION')setTimeout(check,0);});window.addEventListener('pageshow',check);}
 window.addEventListener('pagehide',()=>{conceal();authorized=false;resetTop();clear();});
}
