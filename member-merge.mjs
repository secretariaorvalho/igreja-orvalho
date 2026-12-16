const client=window.supabase?.createClient('https://vjctainlubvwtwbonwbu.supabase.co','sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr');
const el=id=>document.getElementById(id),status=el('status'),panel=el('management');
let principal=null,duplicate=null,busy=false,approved=null; const epochs={principal:0,duplicate:0},timers={};
const node=(tag,text,cls)=>{const n=document.createElement(tag);if(text!=null)n.textContent=text;if(cls)n.className=cls;return n;};
const btn=(label,fn,cls='action secondary')=>{const b=node('button',label,cls);b.type='button';b.addEventListener('click',fn);return b;};
const fmtDate=v=>v?new Intl.DateTimeFormat('pt-BR',{timeZone:'UTC'}).format(new Date(v)):'sem data';
const labels={telefone:'Telefone',email:'E-mail',data_nascimento:'Nascimento',celula_id:'Célula',discipulador_id:'Discipulador',ministerio:'Ministério'};
async function rpc(name,args){const {data,error}=await client.rpc(name,args);if(error)throw Error(error.message);return data;}
function label(m){return m.nome+' · '+fmtDate(m.data_nascimento)+(m.telefone?' · '+m.telefone:'')+' (#'+m.id+')'+(m.vinculado?' · conta vinculada':'');}
function updatePicks(){approved=null;el('pick-principal').textContent=principal?label(principal):'Nenhum selecionado';el('pick-duplicate').textContent=duplicate?label(duplicate):'Nenhum selecionado';el('preview').disabled=!(principal&&duplicate&&principal.id!==duplicate.id)||busy;if(el('review').open)el('review').close();el('merge').disabled=true;}
function renderResults(rows,kind){const box=el('results-'+kind);box.replaceChildren();if(!rows.length){box.append(node('p','Nenhum cadastro encontrado.'));return;}
 for(const m of rows){const row=node('div','','request');row.append(node('p',label(m)),btn('Selecionar',()=>{if(busy)return;if(kind==='principal')principal=m;else duplicate=m;el('q-'+kind).value=m.nome;box.replaceChildren();updatePicks();}));box.append(row);}}
async function search(kind){const q=el('q-'+kind).value.trim(),g=++epochs[kind];if(q.length<3){el('results-'+kind).replaceChildren();return;}
 try{const rows=await rpc('ibo_member_merge_search',{p_q:q});if(g!==epochs[kind])return;renderResults(rows,kind);}catch{if(g===epochs[kind])el('results-'+kind).replaceChildren(node('p','Não foi possível buscar.'));}}
function pairCards(a,b,confirmed=true){const pair=node('div','','merge-pair');for(const [m,keep] of [[a,true],[b,false]]){const card=node('div','');card.append(node('span',keep?'MANTER':'INCORPORAR',keep?'merge-keep':'merge-add'),node('strong','Cadastro #'+m.id),node('p',confirmed?(m.vinculado?'Conta vinculada':'Sem conta vinculada'):'Vínculo a conferir'));pair.append(card);}return pair;}
let suggestionEpoch=0;
async function loadSuggestions(){const box=el('suggestions'),epoch=++suggestionEpoch;box.replaceChildren(node('p','Consultando...'));el('suggestion-count').textContent='';
 try{const rows=await rpc('ibo_member_merge_suggestions');if(epoch!==suggestionEpoch||panel.hidden)return;box.replaceChildren();el('suggestion-count').textContent=rows.length?'· '+rows.length+' encontrado'+(rows.length===1?'':'s'):'';
 if(!rows.length){box.append(node('p','Nenhum possível duplicado encontrado.'));return;}
 for(const s of rows){const row=node('div','','request');row.append(node('strong',s.nome),node('p','Nascimento: '+fmtDate(s.data_nascimento)));const slot=node('div','');row.append(slot);
 const confer=btn('Conferir cadastros',async()=>{if(busy||confer.disabled)return;confer.disabled=true;confer.textContent='Conferindo...';try{const r=await rpc('ibo_member_merge_preview',{p_principal:s.id_a,p_duplicate:s.id_b});if(panel.hidden||epoch!==suggestionEpoch)return;const a=r.principal,b=r.duplicate;principal=b.vinculado&&!a.vinculado?b:a;duplicate=principal===a?b:a;for(const kind of ['principal','duplicate']){epochs[kind]++;clearTimeout(timers[kind]);el('results-'+kind).replaceChildren();}el('q-principal').value=principal.nome;el('q-duplicate').value=duplicate.nome;updatePicks();await previewMerge();}catch{row.append(node('p','Não foi possível conferir. Atualize as sugestões e tente novamente.','warning'));}finally{confer.disabled=false;confer.textContent='Conferir cadastros';}},'action merge-primary');row.append(confer);box.append(row);
 slot.append(pairCards({id:s.id_a},{id:s.id_b},false));
 rpc('ibo_member_merge_preview',{p_principal:s.id_a,p_duplicate:s.id_b}).then(r=>{if(epoch!==suggestionEpoch||panel.hidden)return;const a=r.principal,b=r.duplicate,p=b.vinculado&&!a.vinculado?b:a;slot.replaceChildren(pairCards(p,p===a?b:a));}).catch(()=>{});
 }}
 catch{if(epoch===suggestionEpoch)box.replaceChildren(node('p','Não foi possível carregar as sugestões.'));}}
async function previewMerge(){if(busy||!principal||!duplicate||principal.id===duplicate.id)return;approved=null;busy=true;el('preview').disabled=true;status.textContent='Conferindo...';
 try{const r=await rpc('ibo_member_merge_preview',{p_principal:principal.id,p_duplicate:duplicate.id});const body=el('review-body');body.replaceChildren();
  body.append(node('p','Principal: '+r.principal.nome+' (#'+r.principal.id+')'),node('p','Duplicado: '+r.duplicate.nome+' (#'+r.duplicate.id+'), vai para a lixeira'));
  body.append(node('p',r.fill.length?'Campos vazios do principal que serão completados: '+r.fill.map(c=>labels[c]||c).join(', ')+'.':'Nenhum campo do principal será completado.'));
  const keys=Object.keys(r.moved);body.append(node('p',keys.length?'Registros que passarão para o principal: '+keys.map(k=>k+' ('+r.moved[k]+')').join('; ')+'.':'Nenhum outro registro está ligado ao duplicado.'));
  body.append(node('p','Não há desfazer automático. O duplicado fica na lixeira com a observação da mescla.'));
  if(r.blocked){body.append(node('p',r.blocked,'warning'));el('merge').disabled=true;}
  approved=r.blocked?null:{principal:principal.id,duplicate:duplicate.id};el('merge').disabled=!approved;el('review').showModal();status.textContent=r.blocked?'Mescla bloqueada.':'Confira os dados antes de confirmar.';}
 catch(e){status.textContent='Não foi possível conferir: '+(e.message||'tente novamente.');el('review-body').replaceChildren(node('p',status.textContent,'warning'));el('merge').disabled=true;if(!el('review').open)el('review').showModal();}finally{busy=false;el('preview').disabled=!(principal&&duplicate&&principal.id!==duplicate.id);}}
async function doMerge(){if(busy||!approved||!el('review').open||approved.principal!==principal?.id||approved.duplicate!==duplicate?.id)return;busy=true;el('merge').disabled=true;status.textContent='Mesclando...';
 try{await rpc('ibo_member_merge',{p_principal:principal.id,p_duplicate:duplicate.id,p_confirm:'MESCLAR'});status.textContent='Cadastros mesclados.';principal=null;duplicate=null;for(const kind of ['principal','duplicate']){epochs[kind]++;el('results-'+kind).replaceChildren();el('q-'+kind).value='';}updatePicks();await Promise.all([loadSuggestions(),loadHistory()]);}
 catch(e){status.textContent='Não foi possível mesclar: '+(e.message||'tente novamente.');}finally{busy=false;updatePicks();}}
async function loadHistory(){const box=el('history');box.replaceChildren();try{const rows=await rpc('ibo_member_merge_history');if(!rows.length){box.append(node('p','Nenhuma mescla feita.'));return;}
 for(const h of rows)box.append(node('p',new Intl.DateTimeFormat('pt-BR',{dateStyle:'short',timeStyle:'short',timeZone:'America/Sao_Paulo'}).format(new Date(h.merged_at))+' · '+(h.duplicate_nome||'#'+h.duplicate_id)+' (#'+h.duplicate_id+') para '+(h.principal_nome||'#'+h.principal_id)+' (#'+h.principal_id+')'));}
 catch{box.append(node('p','Não foi possível carregar o histórico.'));}}
async function start(){try{if(!client)throw Error();const {data:s}=await client.auth.getSession();if(!s?.session)throw Error();if(await rpc('ibo_member_merge_can')!==true)throw Error();
  panel.hidden=false;status.textContent='';updatePicks();await Promise.all([loadSuggestions(),loadHistory()]);}
 catch{status.textContent='Acesso reservado à administração, Secretaria e Jornada.';}}
for(const kind of ['principal','duplicate'])el('q-'+kind).addEventListener('input',()=>{if(busy)return;epochs[kind]++;if(kind==='principal')principal=null;else duplicate=null;updatePicks();clearTimeout(timers[kind]);timers[kind]=setTimeout(()=>search(kind),300);});
el('reload').addEventListener('click',loadSuggestions);el('preview').addEventListener('click',previewMerge);el('merge').addEventListener('click',doMerge);
el('cancel').addEventListener('click',()=>{if(!busy)updatePicks();});el('review').addEventListener('cancel',e=>{if(busy)e.preventDefault();else{approved=null;el('merge').disabled=true;}});
client?.auth.onAuthStateChange((e)=>{if(e==='SIGNED_OUT'){suggestionEpoch++;approved=null;principal=null;duplicate=null;updatePicks();el('suggestions').replaceChildren();panel.hidden=true;status.textContent='Sessão encerrada.';}});
start();
