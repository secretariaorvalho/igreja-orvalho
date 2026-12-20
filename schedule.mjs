// Department schedule UI. All eligibility, availability and mutations are enforced by SQL.
const stateLabels={planning:'Configuração',collecting:'Disponibilidades abertas',draft:'Rascunho',published:'Publicada'};
const dateTime=value=>new Intl.DateTimeFormat('pt-BR',{dateStyle:'short',timeStyle:'short',timeZone:'America/Sao_Paulo'}).format(new Date(value));
const day=value=>value.split('-').reverse().join('/');
export function buildSlots(needs,assignments){
 return needs.flatMap(n=>Array.from({length:n.quantity},(_,i)=>({need:n,slot:i+1,assignment:assignments.find(a=>a.need_id===n.id&&a.slot===i+1)||null})));
}
export function availabilitySummary(members,events,availability){
 return members.map(m=>({member:m,answered:events.filter(e=>availability.some(a=>a.member_id===m.id&&a.event_id===e.id)).length,total:events.length}));
}
export async function renderSchedule({client,department,manage=false,output,live,guard}){
 const el=(tag,txt,cls)=>{const e=document.createElement(tag);if(txt!=null)e.textContent=txt;if(cls)e.className=cls;return e;};
 const root=el('section',null,'training-area schedule-area');output.append(root);
 const msg=el('p',null,'training-feedback');msg.setAttribute('role','status');root.append(msg);
 const content=el('div',null,'training-list');root.append(content);
 let period=null,data=null,version=0,active=true,busy=false;
 const connected=()=>active&&live()&&root.isConnected;
 const panel=()=>el('section',null,'training-panel');
 const choice=(parent,label,options)=>{const l=el('label',label),s=el('select');for(const [v,t] of options){const o=el('option',t);o.value=String(v);s.append(o);}l.append(s);parent.append(l);return s;};
 const field=(parent,label,type,value='')=>{const l=el('label',label),i=el('input');i.type=type;i.value=value;l.append(i);parent.append(l);return i;};
 const button=(label,fn)=>{const b=el('button',label,'action');b.type='button';b.onclick=async()=>{if(!connected()||busy||!b.isConnected)return;busy=true;b.disabled=true;msg.textContent='';try{await fn();}catch(e){if(connected())msg.textContent=e.message||'Não foi possível concluir.';}finally{busy=false;if(connected())b.disabled=false;}};return b;};
 async function call(name,args){await guard();if(!connected())throw Error('Tela alterada.');const r=await client.rpc(name,args);if(r.error)throw Error(r.error.message||'Não foi possível concluir.');await guard();if(!connected())throw Error('Tela alterada.');return r.data;}
 async function refresh(){const v=++version;const d=await call('ibo_schedule_snapshot',{p_department:department,p_manage:manage,p_period:period});if(v!==version||!connected())return;data=d;draw();}
 async function act(action,payload={},success='Alteração salva.'){const result=await call('ibo_schedule_action',{p_department:department,p_action:action,p_data:{period_id:period,...payload}});if(action==='create_period')period=result.period_id;await refresh();if(connected())msg.textContent=success;}
 function draw(){
 if(!connected())return;content.replaceChildren();
 const toolbar=panel();toolbar.append(el('h3',manage?'Gerenciar escala':'Escalas do departamento'));
 if(data.periods.length){const sel=choice(toolbar,'Período',[['','Selecione um período'],...data.periods.map(p=>[p.id,day(p.first_day)+' – '+day(p.last_day)+' · '+stateLabels[p.state]])]);sel.value=period==null?'':String(period);sel.onchange=async()=>{if(busy)return;period=sel.value?Number(sel.value):null;try{await refresh();}catch(e){if(connected())msg.textContent=e.message;}};}
 else toolbar.append(el('p','Nenhuma escala disponível.'));
 content.append(toolbar);
 if(manage&&data.manager){
 const setup=panel();setup.append(el('h3','Funções e habilitações'));
 const name=field(setup,'Nova função','text');name.maxLength=80;
 setup.append(button('Adicionar função',async()=>{if(!name.value.trim())throw Error('Informe o nome da função.');await act('role',{name:name.value.trim()});}));
 if(data.roles.length){
 const users=el('details');users.append(el('summary','Configurar habilitações'));
 for(const r of data.roles){
 const role=el('details');role.append(el('summary',r.name));if(r.general_role)role.append(el('p','Todos os membros ativos do departamento.'));
 else for(const m of data.members){const line=el('div',null,'schedule-row');line.append(el('span',m.name));const enabled=m.roles.includes(r.id);line.append(button(enabled?'Remover habilitação':'Habilitar',()=>act('qualify',{role_id:r.id,member_id:m.id,enabled:!enabled})));role.append(line);}
 users.append(role);
 }setup.append(users);}
 content.append(setup);
 const create=panel();create.append(el('h3','Novo período'));
 const start=field(create,'Data inicial','date'),end=field(create,'Data final','date');create.append(button('Criar período',async()=>{if(!start.value||!end.value)throw Error('Informe as duas datas.');await act('create_period',{first_day:start.value,last_day:end.value},'Período criado. Configure as vagas por culto.');}));content.append(create);
 }
 const p=data.periods.find(p=>p.id===period);if(!p)return;
 const assigned=buildSlots(data.needs,data.assignments);
 const neededEvents=data.events.filter(e=>data.needs.some(n=>n.event_id===e.id));
 const info=panel();info.append(el('h3',stateLabels[p.state]));content.append(info);
 if(manage&&data.manager){
 if(p.state==='planning'){
 info.append(el('p','Defina quantas pessoas são necessárias em cada culto e função. Use zero para remover uma necessidade.'));
 if(!data.events.length)info.append(el('p','Não há cultos cadastrados neste período.'));
 else if(data.roles.length){
 const event=choice(info,'Culto',data.events.map(e=>[e.id,dateTime(e.starts_at)+' · '+e.title]));
 const role=choice(info,'Função',data.roles.map(r=>[r.id,r.name]));const qty=field(info,'Quantidade de pessoas','number','1');qty.min=0;qty.max=30;
 info.append(button('Salvar vagas',async()=>{const q=Number(qty.value);if(!Number.isInteger(q)||q<0||q>30)throw Error('Quantidade inválida.');await act('need',{event_id:Number(event.value),role_id:Number(role.value),quantity:q});}));
 }
 for(const n of data.needs){const e=data.events.find(x=>x.id===n.event_id);const row=el('div',null,'schedule-row');row.append(el('span',(e?dateTime(e.starts_at)+' · '+e.title:'Culto alterado')+' · '+n.role+' ('+n.quantity+')'));row.append(button('Remover',()=>act('need',{event_id:n.event_id,role_id:n.role_id,quantity:0})));info.append(row);}
 info.append(button('Abrir disponibilidades',async()=>{if(!data.needs.length)throw Error('Configure as vagas primeiro.');await act('open',{},'Disponibilidades abertas.');}));
 }
 if(p.state==='collecting'||p.state==='draft'){
 const responses=availabilitySummary(data.members,neededEvents,data.availability);
 const complete=responses.filter(r=>r.total>0&&r.answered===r.total).length;
 info.append(el('strong',complete+' de '+responses.length+' membros responderam todas as datas.'));
 const detail=el('details');detail.append(el('summary','Ver respostas e pendências'));
 for(const r of responses){const avail=data.availability.filter(a=>a.member_id===r.member.id&&a.available).length;detail.append(el('p',r.member.name+' · '+r.answered+'/'+r.total+' respostas · '+avail+' disponíveis'));}
 info.append(detail,button(p.state==='draft'?'Gerar novamente':'Gerar escala',async()=>{if(p.state==='draft'&&!confirm('Regerar a escala e substituir o rascunho atual?'))return;if(p.state==='collecting'&&complete<responses.length&&!confirm('Há membros que ainda não responderam todas as datas. Gerar considerando somente as disponibilidades informadas?'))return;await act('generate',{},'Rascunho gerado. Confira as vagas e os alertas.');}),button('Voltar à configuração',async()=>{if(confirm('Voltar à configuração? O rascunho será descartado, mas as respostas existentes serão mantidas.'))await act('reopen');}));
 }
 if(p.state==='draft'){const vacant=assigned.filter(a=>!a.assignment).length;info.append(el('strong',vacant+' vagas descobertas'),button('Publicar escala',async()=>{const yes=vacant?confirm('Ainda há '+vacant+' vagas descobertas. Publicar mesmo assim?'):confirm('Publicar a escala para o departamento?');if(yes)await act('publish',{allow_vacancies:vacant>0},'Escala publicada.');}));}
 }else if(p.state==='collecting'&&data.member_id){
 info.append(el('p','Marque as datas em que poderá servir. As datas desmarcadas serão registradas como indisponíveis.'));
 const boxes=[];
 for(const e of neededEvents){const l=el('label',null,'schedule-check'),i=el('input');i.type='checkbox';i.checked=data.availability.some(a=>a.event_id===e.id&&a.available);i.disabled=Date.parse(e.starts_at)<=Date.now();l.append(i,el('span',dateTime(e.starts_at)+' · '+e.title));info.append(l);boxes.push([e,i]);}
 info.append(button('Salvar disponibilidade',async()=>{const dates=Object.fromEntries(boxes.filter(([e,i])=>!i.disabled).map(([e,i])=>[e.id,i.checked]));await act('availability',{dates},'Disponibilidade registrada.');}));
 }else if(p.state==='draft')info.append(el('p','O gestor está preparando a escala. Aguarde a publicação.'));
 if(p.state==='published'||(manage&&p.state==='draft')){
 for(const e of neededEvents){
 const eventPanel=panel();eventPanel.append(el('h3',e.title),el('caption',dateTime(e.starts_at)));
 for(const s of assigned.filter(x=>x.need.event_id===e.id)){
 const row=el('div',null,'schedule-slot');row.append(el('strong',s.need.role+' · '+s.slot),el('span',s.assignment?s.assignment.name:'Vaga descoberta',s.assignment?'':'schedule-warning'));
 if(s.assignment?.rest_warning)row.append(el('small','Atenção: culto próximo ou consecutivo.','schedule-warning'));
 if(manage&&p.state==='draft'){
 const r=data.roles.find(r=>r.id===s.need.role_id);
 const candidates=data.members.filter(m=>(r?.general_role||m.roles.includes(s.need.role_id))&&data.availability.some(a=>a.event_id===e.id&&a.member_id===m.id&&a.available));
 const sel=choice(row,'Ajustar vaga',[['','Deixar vaga descoberta'],...candidates.map(m=>[m.id,m.name])]);sel.value=s.assignment?String(s.assignment.member_id):'';
 row.append(button('Salvar ajuste',()=>act('assign',{need_id:s.need.id,slot:s.slot,member_id:sel.value?Number(sel.value):null})));
 }
 if(p.state==='published'&&s.assignment?.member_id===data.member_id&&Date.parse(e.starts_at)>Date.now()&&!data.covers.some(c=>c.need_id===s.need.id&&c.slot===s.slot&&c.state==='open')){
 row.append(button('Solicitar cobertura',async()=>{if(confirm('Solicitar que outro participante habilitado assuma este serviço? Você continuará na escala até alguém aceitar.'))await act('cover_request',{need_id:s.need.id,slot:s.slot},'Cobertura solicitada.');}));
 }eventPanel.append(row);
 }content.append(eventPanel);
 }
 if(data.needs.some(n=>!n.valid_event))content.append(el('p','Há cultos modificados ou retirados da agenda. Consulte o gestor.','schedule-warning'));
 if(p.state==='published'){
 const covers=panel();covers.append(el('h3','Solicitações de cobertura'));
 if(!data.covers.length)covers.append(el('p','Nenhuma solicitação de cobertura.'));
 for(const c of data.covers){const n=data.needs.find(x=>x.id===c.need_id),e=data.events.find(x=>x.id===n?.event_id);
 const row=el('div',null,'schedule-slot');row.append(el('strong',n?.role||'Serviço'),el('p',(e?dateTime(e.starts_at)+' · '+e.title+' · ':'')+c.requester_name),el('small',c.state==='open'?'Aguardando cobertura':c.state==='accepted'?'Cobertura aceita':'Cancelada'));
 if(c.can_accept)row.append(button('Assumir cobertura',async()=>{if(confirm(c.rest_warning?'Você possui um culto próximo. Deseja assumir mesmo assim?':'Confirma que está disponível para assumir este culto?'))await act('cover_accept',{cover_id:c.id},'Cobertura confirmada. A escala foi atualizada.');}));
 if(c.state==='open'&&(manage||c.requester===data.member_id))row.append(button('Cancelar solicitação',()=>act('cover_cancel',{cover_id:c.id})));covers.append(row);
 }content.append(covers);
 }
 }
 }
 await refresh();
 return ()=>{active=false;version++;};
}
