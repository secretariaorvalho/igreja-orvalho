const client=window.supabase?.createClient('https://vjctainlubvwtwbonwbu.supabase.co','sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr');
const el=id=>document.getElementById(id),status=el('status'),panel=el('management');
let principal=null,duplicate=null,busy=false,epoch=0,timer=0;
const node=(tag,text,cls)=>{const n=document.createElement(tag);if(text!=null)n.textContent=text;if(cls)n.className=cls;return n;};
const btn=(label,fn,cls='action secondary')=>{const b=node('button',label,cls);b.type='button';b.addEventListener('click',fn);return b;};
const fmtDate=v=>v?new Intl.DateTimeFormat('pt-BR',{timeZone:'UTC'}).format(new Date(v)):'sem data';
const labels={telefone:'Telefone',email:'E-mail',data_nascimento:'Nascimento',celula_id:'Célula',discipulador_id:'Discipulador',ministerio:'Ministério'};
async function rpc(name,args){const {data,error}=await client.rpc(name,args);if(error)throw Error(error.message);return data;}
function label(m){return m.nome+' · '+fmtDate(m.data_nascimento)+(m.telefone?' · '+m.telefone:'')+' (#'+m.id+')'+(m.vinculado?' · conta vinculada':'');}
function updatePicks(){el('pick-principal').textContent=principal?label(principal):'nenhum';el('pick-duplicate').textContent=duplicate?label(duplicate):'nenhum';el('preview').disabled=!(principal&&duplicate&&principal.id!==duplicate.id)||busy;el('review').hidden=true;el('confirm').value='';el('merge').disabled=true;}
function renderResults(rows){const box=el('results');box.replaceChildren();if(!rows.length){box.append(node('p','Nenhum cadastro encontrado.'));return;}
 for(const m of rows){const row=node('div','');row.className='request';row.append(node('p',label(m)));const a=node('div','');a.className='actions';
  a.append(btn('Definir como principal',()=>{principal=m;updatePicks();}),btn('Definir como duplicado',()=>{duplicate=m;updatePicks();}));row.append(a);box.append(row);}}
async function search(){const q=el('q').value.trim();const g=++epoch;if(q.length<3){el('results').replaceChildren();return;}
 try{const rows=await rpc('ibo_member_merge_search',{p_q:q});if(g!==epoch)return;renderResults(rows);}catch{if(g===epoch)el('results').replaceChildren(node('p','Não foi possível buscar.'));}}
async function loadSuggestions(){const box=el('suggestions');box.replaceChildren(node('p','Consultando...'));
 try{const rows=await rpc('ibo_member_merge_suggestions');box.replaceChildren();if(!rows.length){box.append(node('p','Nenhum duplicado óbvio encontrado.'));return;}
  for(const s of rows){const row=node('div','');row.className='request';row.append(node('p',s.nome+' · '+fmtDate(s.data_nascimento)+' · cadastros #'+s.id_a+' e #'+s.id_b));
   row.append(btn('Conferir',async()=>{try{const found=await rpc('ibo_member_merge_search',{p_q:s.nome});const a=found.find(m=>m.id===s.id_a),b=found.find(m=>m.id===s.id_b);if(!a||!b)throw Error();principal=a;duplicate=b;updatePicks();status.textContent='Escolha qual cadastro continua como principal (troque se precisar) e clique em Ver o que será mesclado.';}catch{status.textContent='Não foi possível carregar esses cadastros.';}}));box.append(row);}}
 catch{box.replaceChildren(node('p','Não foi possível carregar as sugestões.'));}}
async function previewMerge(){if(busy)return;busy=true;el('preview').disabled=true;status.textContent='Conferindo...';
 try{const r=await rpc('ibo_member_merge_preview',{p_principal:principal.id,p_duplicate:duplicate.id});const body=el('review-body');body.replaceChildren();
  body.append(node('p','Principal: '+r.principal.nome+' (#'+r.principal.id+')'),node('p','Duplicado: '+r.duplicate.nome+' (#'+r.duplicate.id+'), vai para a lixeira'));
  body.append(node('p',r.fill.length?'Campos vazios do principal que serão completados: '+r.fill.map(c=>labels[c]||c).join(', ')+'.':'Nenhum campo do principal será completado.'));
  const keys=Object.keys(r.moved);body.append(node('p',keys.length?'Registros que passarão para o principal: '+keys.map(k=>k+' ('+r.moved[k]+')').join('; ')+'.':'Nenhum outro registro está ligado ao duplicado.'));
  body.append(node('p','Não há desfazer automático. O duplicado fica na lixeira com a observação da mescla.'));
  if(r.blocked){body.append(node('p',r.blocked,'warning'));el('merge').disabled=true;}
  el('review').hidden=false;status.textContent=r.blocked?'Mescla bloqueada.':'Confira e digite MESCLAR para confirmar.';}
 catch(e){status.textContent='Não foi possível conferir: '+(e.message||'tente novamente.');}finally{busy=false;el('preview').disabled=!(principal&&duplicate);}}
async function doMerge(){if(busy||el('confirm').value!=='MESCLAR')return;if(!confirm('Mesclar os cadastros? Não há desfazer automático.'))return;busy=true;el('merge').disabled=true;status.textContent='Mesclando...';
 try{await rpc('ibo_member_merge',{p_principal:principal.id,p_duplicate:duplicate.id,p_confirm:'MESCLAR'});status.textContent='Cadastros mesclados.';principal=null;duplicate=null;el('results').replaceChildren();el('q').value='';updatePicks();await Promise.all([loadSuggestions(),loadHistory()]);}
 catch(e){status.textContent='Não foi possível mesclar: '+(e.message||'tente novamente.');}finally{busy=false;updatePicks();}}
async function loadHistory(){const box=el('history');box.replaceChildren();try{const rows=await rpc('ibo_member_merge_history');if(!rows.length){box.append(node('p','Nenhuma mescla feita.'));return;}
 for(const h of rows)box.append(node('p',new Intl.DateTimeFormat('pt-BR',{dateStyle:'short',timeStyle:'short',timeZone:'America/Sao_Paulo'}).format(new Date(h.merged_at))+' · '+(h.duplicate_nome||'#'+h.duplicate_id)+' (#'+h.duplicate_id+') para '+(h.principal_nome||'#'+h.principal_id)+' (#'+h.principal_id+')'));}
 catch{box.append(node('p','Não foi possível carregar o histórico.'));}}
async function start(){try{if(!client)throw Error();const {data:s}=await client.auth.getSession();if(!s?.session)throw Error();if(await rpc('ibo_member_merge_can')!==true)throw Error();
  panel.hidden=false;status.textContent='';updatePicks();await Promise.all([loadSuggestions(),loadHistory()]);}
 catch{status.textContent='Acesso reservado à administração, Secretaria e Jornada.';}}
el('q').addEventListener('input',()=>{clearTimeout(timer);timer=setTimeout(search,300);});
el('reload').addEventListener('click',loadSuggestions);el('preview').addEventListener('click',previewMerge);el('merge').addEventListener('click',doMerge);
el('confirm').addEventListener('input',()=>{el('merge').disabled=el('confirm').value!=='MESCLAR'||busy||!!el('review-body').querySelector('.warning');});
client?.auth.onAuthStateChange((e)=>{if(e==='SIGNED_OUT'){panel.hidden=true;status.textContent='Sessão encerrada.';}});
start();
