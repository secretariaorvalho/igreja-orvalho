import {createIboApi} from './ibo-api.mjs';
import {sortServedTops} from './top-history.mjs';
// Intentionally disabled until explicit activation and verified server grants.
const enabled=typeof window.supabase?.createClient==='function';
const client=enabled?window.supabase?.createClient("https://vjctainlubvwtwbonwbu.supabase.co","sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr"):null;
const api=createIboApi(client,{enabled});
const root=document.querySelector('[data-ibo-personal]');
const status=root?.querySelector('[data-personal-status]');
const output=root?.querySelector('[data-output]');
let generation=0,authorized=false,editingTop=null,agendaPeriod=30,agendaRows=[];
const protectedMain=document.querySelector('main');
function conceal(){if(protectedMain)protectedMain.style.setProperty('display','none','important');}
function rejectAccess(){if(!protectedMain)return;conceal();location.replace('./portal.html');}
function reveal(){if(protectedMain)protectedMain.style.removeProperty('display');}
conceal();
const topForm=root?.querySelector('[data-top-form]');
function resetTop(){editingTop=null;if(topForm){topForm.reset();topForm.querySelector('h3').textContent='Registrar TOP servido';topForm.querySelector('[type=submit]').textContent='Salvar TOP';}}
const labels={profile_status:'Situação',title:'Título',body:'Conteúdo',starts_at:'Início',ends_at:'Término',location:'Local',full_name:'Nome',member_id:'Cadastro',birth_date:'Nascimento',phone:'Telefone',email:'E-mail',cell_name:'Célula',ministry:'Ministério',lgnd_number:'Nº LGND',top:'TOP',top_date:'Data inicial',top_end_date:'Data final',served_roles:'Funções servidas',track:'Track',city:'Cidade',uf:'UF',country:'País',day:'Dia',month:'Mês',direction:'Vínculo',kind:'Tipo',created_at:'Recebida em',read_at:'Lida em'};
const month=()=>Number(new Intl.DateTimeFormat('en-US',{month:'numeric',timeZone:'America/Sao_Paulo'}).format(new Date()));
const audience=document.body.classList.contains('legend-page')?'legend':'church';
const readers={events:()=>api.content(audience,'event'),announcements:()=>api.content(audience,'announcement'),devotionals:()=>api.content(audience,'devotional'),member:()=>api.member(),legend:async()=>{const active=await api.legend();const before=await client.auth.getUser();if(before.error||!before.data?.user?.id)throw Error('Sessão inválida');const [pending,personal]=await Promise.all([client.rpc('ibo_my_legend_profile_request'),client.rpc('ibo_my_legend_personal')]);const after=await client.auth.getUser();if(pending.error||personal.error||after.error||after.data?.user?.id!==before.data.user.id)throw Error('Sessão inválida');return pending.data?[{...pending.data,profile_status:'Aguardando aprovação'}]:active.map(x=>({...x,...personal.data,profile_status:'Cadastro aprovado'}));},tops:()=>api.tops(),prayer:()=>api.prayer(),memberBirthdays:()=>api.memberBirthdays(month()),legendBirthdays:()=>api.legendBirthdays(month()),notifications:()=>api.notifications()};
function clear(){generation++;agendaRows=[];output?.replaceChildren();}
function render(rows,key,filtered=false){
 if(!Array.isArray(rows))throw Error('Resposta inválida');
 output.replaceChildren();
 if(key==='events'&&!filtered){agendaRows=rows;renderAgenda();return;}
 if(key==='tops'){renderTopList(sortServedTops(rows));return;}
 if(key==='prayer'){renderPrayer(rows);return;}
 if(key==='legend'){for(const row of rows)renderLegendProfile(row);return;}
 for(const row of rows){
  const item=document.createElement('dl');
  for(const [key,label] of Object.entries(labels)){
   if(!(key in row))continue;
   const dt=document.createElement('dt');dt.textContent=label;
   const dd=document.createElement('dd');dd.textContent=typeof row[key]==='string' && /^\d{4}-\d{2}-\d{2}$/.test(row[key]) ? row[key].split('-').reverse().join('/') : typeof row[key]==='string' && ['starts_at','ends_at','created_at','read_at'].includes(key) && Number.isFinite(Date.parse(row[key])) ? new Intl.DateTimeFormat('pt-BR',{dateStyle:'short',timeStyle:'short',timeZone:'America/Sao_Paulo'}).format(new Date(row[key])) : Array.isArray(row[key])?(row[key].join(', ')||'Não informado'):String(row[key]??'—');
   item.append(dt,dd);
  }
  if(row.kind==='event' && (row.registration_open===true||row.registered===true)){
   const button=document.createElement('button');button.type='button';button.textContent=row.registered?'Cancelar inscrição':'Inscrever-me';
   button.addEventListener('click',()=>mutate(button,()=>api.registerEvent(row.id,row.registered===true),'events'));
   item.append(button);
  }
  if('read_at' in row && !row.read_at){
   const button=document.createElement('button');button.type='button';button.textContent='Marcar como lida';
   button.addEventListener('click',()=>mutate(button,()=>api.readNotification(row.id),'notifications'));item.append(button);
  }
  output.append(item);
 }
}

function renderAgenda(){
 const now=new Date(),limit=new Date(now);if(agendaPeriod===365){const day=limit.getDate();limit.setDate(1);limit.setFullYear(limit.getFullYear()+1);const last=new Date(limit.getFullYear(),limit.getMonth()+1,0).getDate();limit.setDate(Math.min(day,last));}else limit.setDate(limit.getDate()+agendaPeriod);limit.setHours(23,59,59,999);
 const rows=agendaRows.filter(r=>Number.isFinite(Date.parse(r.starts_at))&&new Date(r.starts_at)<=limit).sort((a,b)=>Date.parse(a.starts_at)-Date.parse(b.starts_at));
 render(rows,'events',true);
 const nav=document.createElement('div');nav.className='agenda-period';nav.setAttribute('role','group');nav.setAttribute('aria-label','Período da agenda');nav.style.cssText='display:flex;gap:8px;flex-wrap:wrap;margin:0 0 16px';
 for(const [days,label] of [[30,'30 dias'],[90,'90 dias'],[365,'Anual']]){const b=document.createElement('button');b.type='button';b.textContent=label;b.setAttribute('aria-pressed',String(days===agendaPeriod));b.style.cssText='flex:1;min-width:75px;border:1px solid #78a4af;border-radius:9px;padding:10px;background:'+(days===agendaPeriod?'#b95119':'#123f50')+';color:white';b.onclick=()=>{if(!authorized)return;agendaPeriod=days;renderAgenda();};nav.append(b);}
 output.prepend(nav);const info=document.createElement('p');info.textContent=rows.length?rows.length+' evento(s) no período.':'Nenhum evento neste período.';nav.after(info);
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
 const edit=make('button','Editar');edit.type='button';edit.onclick=()=>{if(!authorized||!topForm)return;resetTop();editingTop=row.id;for(const [k,v] of Object.entries({top:row.top,date:row.top_date,endDate:row.top_end_date,track:row.track,city:row.city,uf:row.uf,country:row.country})){topForm.elements.namedItem(k).value=v??'';}topForm.querySelectorAll('[name=servedRoles]').forEach(x=>x.checked=(row.served_roles||[]).includes(x.value));topForm.querySelector('h3').textContent='Editar TOP servido';topForm.querySelector('[type=submit]').textContent='Salvar alterações';topForm.hidden=false;topForm.scrollIntoView({block:'start'});};
 const del=make('button','Excluir','top-delete');del.type='button';del.onclick=()=>{if(!authorized||!confirm('Excluir este TOP do seu histórico?'))return;resetTop();topForm.hidden=true;mutate(del,()=>api.deleteTop(row.id),'tops');};actions.append(edit,del);card.append(actions);list.append(card);
}

async function load(key){
 if(!authorized||!readers[key])return;
 clear();const current=generation;status.textContent='Consultando...';
 try{const rows=await readers[key]();if(current!==generation)return;render(rows,key);status.textContent=key==='legend'&&rows[0]?.profile_status==='Aguardando aprovação'?'Seu cadastro foi salvo e está aguardando aprovação.':rows.length?'Consulta concluída.':'Nenhum registro disponível.';}
 catch{if(current===generation){clear();status.textContent='Não foi possível consultar. Verifique sua sessão e autorização.';}}
}
async function mutate(button,action,key){
 const current=generation;button.disabled=true;
 try{const result=await action();if(result===false)throw Error('Operação não confirmada');if(current===generation)await load(key);}
 catch{if(current===generation){status.textContent=key==='events'?'Não foi possível alterar a inscrição. Confira as vagas e o prazo.':'Não foi possível concluir a operação. Tente novamente.';button.disabled=false;}}
}
if(root){
 const form=root.querySelector('[data-top-form]');
 if(form){form.addEventListener('ibo-new-top',resetTop);form.querySelectorAll('input,button').forEach(x=>x.disabled=true);
 form.addEventListener('submit',async e=>{e.preventDefault();if(!authorized)return;const feedback=form.querySelector('[data-top-feedback]');const formData=new FormData(form);const data=Object.fromEntries(formData);data.servedRoles=formData.getAll('servedRoles');const button=form.querySelector('button');const current=generation;const say=message=>{if(feedback)feedback.textContent=message;else status.textContent=message;};if(!data.date||!data.endDate||data.endDate<data.date){say('Informe um período válido.');return;}if(!data.servedRoles.length){say('Selecione pelo menos uma função.');return;}button.disabled=true;say('Salvando...');try{const linked=await api.legend();if(current!==generation)return;if(!linked.length)throw Error('Vínculo ausente');const id=editingTop===null?await api.addTop(data):await api.editTop(editingTop,data);if(!id)throw Error('Sem confirmação');if(current!==generation)return;resetTop();form.hidden=true;await load('tops');status.textContent='TOP salvo com sucesso.';}catch{if(current===generation)say('Não foi possível salvar. Confira o vínculo, o período e se o TOP já foi cadastrado.');}finally{if(authorized)button.disabled=false;}});}

 root.addEventListener('ibo-legend-saved',()=>load('legend'));
 root.querySelectorAll('[data-read]').forEach(b=>{b.disabled=true;b.addEventListener('click',()=>{resetTop();if(b.dataset.read==='events')agendaPeriod=30;load(b.dataset.read);});});
 if(!enabled){status.textContent='Serviço indisponível. Recarregue a página.';rejectAccess();}
 if(client){async function check(){conceal();clear();const current=generation;authorized=false;root.querySelectorAll('[data-read], [data-top-form] input, [data-top-form] button').forEach(x=>x.disabled=true);try{const {data,error}=await client.auth.getUser();if(current!==generation)return;authorized=!error&&!!data?.user?.id;if(!authorized&&protectedMain){rejectAccess();return;}let linked=false;if(authorized&&form){try{linked=(await api.legend()).length>0;}catch{linked=false;}if(current!==generation)return;}root.querySelectorAll('[data-read], [data-top-form] input, [data-top-form] button').forEach(x=>x.disabled=!authorized);if(form&&!linked)form.querySelectorAll('input,button').forEach(x=>x.disabled=true);if(authorized)reveal();status.textContent=authorized?(form&&!linked?'Sua conta ainda não possui vínculo ativo de Legendário. Solicite a vinculação à Gestão.':'Selecione uma consulta.'):'Entre pelo portal para acessar seus dados.';}catch{if(current===generation){status.textContent='Não foi possível validar a sessão.';rejectAccess();}}}client.auth.onAuthStateChange(event=>{if(event==='SIGNED_OUT'){rejectAccess();authorized=false;clear();root.querySelectorAll('[data-read], [data-top-form] input, [data-top-form] button').forEach(x=>x.disabled=true);status.textContent='Sessão encerrada.';}else if(event==='SIGNED_IN'||event==='INITIAL_SESSION')setTimeout(check,0);});window.addEventListener('pageshow',check);}
 window.addEventListener('pagehide',()=>{conceal();authorized=false;resetTop();clear();});
}
