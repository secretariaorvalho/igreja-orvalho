// Private training area; all writes and reads use scoped RPCs and Storage RLS.
export function normalizeVideo(value){
 const s=value.trim();if(!s)return null;
 const u=new URL(s);if(u.protocol!=='https:'||u.username||u.password||u.port)throw Error('Informe um link HTTPS do YouTube.');
 let id;if(['youtube.com','www.youtube.com','m.youtube.com'].includes(u.hostname)){
 if(u.pathname==='/watch')id=u.searchParams.get('v');
 else if(/^\/(shorts|embed|live)\//.test(u.pathname))id=u.pathname.split('/')[2];
 }else if(u.hostname==='youtu.be')id=u.pathname.slice(1);
 if(!/^[A-Za-z0-9_-]{11}$/.test(id||''))throw Error('Informe um link válido do YouTube.');
 return 'https://www.youtube.com/watch?v='+id;
}
export const maxFileBytes=10*1024*1024;
const mime={pdf:'application/pdf',doc:'application/msword',docx:'application/vnd.openxmlformats-officedocument.wordprocessingml.document',ppt:'application/vnd.ms-powerpoint',pptx:'application/vnd.openxmlformats-officedocument.presentationml.presentation'};
export function trainingFileType(file){
 const ext=file.name.split('.').pop().toLowerCase();if(!Object.hasOwn(mime,ext)||file.size<1||file.size>maxFileBytes||file.name.length>200||/[\x00-\x1f]/.test(file.name))throw Error('Use PDF, Word ou PowerPoint de até 10 MB.');
 return mime[ext];
}
export async function renderTraining({client,output,status,live}){
 const node=(tag,txt,cls)=>{const n=document.createElement(tag);if(txt!=null)n.textContent=txt;if(cls)n.className=cls;return n;};
 const wrap=node('section',null,'training-area');output.append(wrap);
 const msg=node('p',null,'training-feedback');msg.setAttribute('role','status');wrap.append(msg);
 const body=node('div',null,'training-list');wrap.append(body);
 const current=await client.auth.getUser();const uid=current.data?.user?.id;
 if(current.error||!uid||!live())throw Error('Sessão inválida.');
 async function guard(){const r=await client.auth.getUser();if(!live()||r.error||r.data?.user?.id!==uid)throw Error('Sessão alterada.');}
 async function rpc(name,args={}){await guard();const r=await client.rpc('ibo_training_'+name,args);if(r.error)throw Error('Não foi possível concluir. Confira os dados e permissões.');await guard();return r.data;}
 const db=client.storage.from('ibo-training');
 const panel=()=>node('section',null,'training-panel');
 const button=(label,work)=>{const b=node('button',label,'action');b.type='button';b.onclick=async()=>{if(!live()||!b.isConnected)return;b.disabled=true;msg.textContent='';try{await work();}catch(e){if(live())msg.textContent=e.message||'Não foi possível concluir.';}finally{if(live())b.disabled=false;}};return b;};
 const field=(parent,label,tag,name,value='',max)=>{const l=node('label',label),i=node(tag);i.name=name;if(tag!=='select'&&tag!=='input'&&tag!=='textarea')throw Error();if(max)i.maxLength=max;if(tag!=='select')i.value=value??'';l.append(i);parent.append(l);return i;};
 let departments=[],lessons=[],selected='',manage=false,version=0;
 async function refresh(){const n=++version;const [d,l]=await Promise.all([rpc('departments'),rpc('list')]);if(!live()||n!==version)return;departments=d||[];lessons=l||[];if(!departments.some(x=>x.department===selected))selected=departments[0]?.department||'';draw();}
 function draw(){
 if(!live())return;body.replaceChildren();
 if(!departments.length){body.append(node('p','Nenhum departamento vinculado ao seu cadastro.'));return;}
 const toolbar=panel();const sel=field(toolbar,'Departamento','select','department');
 for(const d of departments){const o=node('option',d.department);o.value=d.department;sel.append(o);}sel.value=selected;
 sel.onchange=()=>{selected=sel.value;manage=false;draw();};
 const manager=departments.find(d=>d.department===selected)?.can_manage;
 const list=lessons.filter(l=>l.department===selected);
 const published=list.filter(l=>l.state==='published');const done=published.filter(l=>l.completed).length;
 if(manager){toolbar.append(button(manage?'Ver como participante':'Gerenciar treinamentos',async()=>{manage=!manage;draw();}));if(manage)toolbar.append(button('+ Nova aula',async()=>edit(null)));}
 if(!manage){toolbar.append(node('strong',done+' de '+published.length+' aulas concluídas'));if(published.length){const bar=node('progress');bar.max=published.length;bar.value=done;bar.setAttribute('aria-label','Progresso de treinamento');toolbar.append(bar);}}
 body.append(toolbar);
 const visible=manage?list:published;if(!visible.length){body.append(node('p',manage?'Nenhuma aula cadastrada. Crie a primeira aula.':'Nenhum treinamento publicado para este departamento.'));return;}
 let lastCourse,lastModule,group;
 for(const l of visible){
 if(l.course!==lastCourse){group=panel();group.append(node('h3',l.course));body.append(group);lastCourse=l.course;lastModule=null;}
 if(l.module!==lastModule){group.append(node('h4',l.module));lastModule=l.module;}
 const details=node('details',null,'training-lesson'),summary=node('summary',l.position+'. '+l.title+(manage?' · '+({draft:'Rascunho',published:'Publicado',archived:'Arquivado'}[l.state]):l.completed?' · Concluída':''));details.append(summary);
 if(l.body)details.append(node('p',l.body,'training-text'));
 if(l.video_url){try{const url=normalizeVideo(l.video_url),a=node('a','Assistir no YouTube','action');a.href=url;a.target='_blank';a.rel='noopener noreferrer';details.append(a);}catch{}}
 if(l.file_name&&l.has_file)details.append(button('Baixar '+l.file_name,async()=>{await guard();const r=await db.download(l.id+'/material');if(r.error||!r.data)throw Error('Arquivo indisponível.');await guard();const url=URL.createObjectURL(r.data);const a=node('a');a.href=url;a.download=l.file_name;document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),1000);}));
 if(manage){
 if(l.state!=='archived')details.append(button('Editar aula',async()=>edit(l)));
 if(l.state==='draft')details.append(button('Publicar aula',async()=>{if(l.file_name&&!l.has_file)throw Error('Envie o arquivo antes de publicar.');if(!l.body.trim()&&!l.video_url&&!l.file_name)throw Error('Adicione conteúdo antes de publicar.');await rpc('state',{p_id:l.id,p_revision:l.revision,p_action:'publish'});await refresh();msg.textContent='Aula publicada.';}));
 if(l.state!=='archived')details.append(button('Arquivar',async()=>{if(!confirm('Arquivar esta aula? Ela deixará de aparecer aos participantes.'))return;await rpc('state',{p_id:l.id,p_revision:l.revision,p_action:'archive'});await refresh();msg.textContent='Aula arquivada.';}));
 if(l.state!=='draft')details.append(button('Acompanhar participantes',async()=>{const rows=await rpc('report',{p_id:l.id});if(!details.isConnected)return;details.querySelector('.training-report')?.remove();const report=node('div',null,'training-report');report.append(node('strong',rows.filter(r=>r.completed_at).length+' de '+rows.length+' concluíram'));for(const r of rows)report.append(node('p',r.full_name+' — '+(r.completed_at?'Concluído':'Pendente')));details.append(report);}));
 }else details.append(button(l.completed?'Desmarcar conclusão':'Marcar como concluída',async()=>{await rpc('complete',{p_id:l.id,p_done:!l.completed});await refresh();msg.textContent=l.completed?'Conclusão desmarcada.':'Aula concluída!';}));
 group.append(details);
 }
 }
 function edit(l){
 if(!manage||!departments.some(d=>d.department===selected&&d.can_manage))return;
 body.querySelector('form')?.remove();
 const form=node('form',null,'training-panel');form.append(node('h3',l?'Editar aula':'Nova aula'));
 const course=field(form,'Treinamento','input','course',l?.course,120);course.required=true;
 const module=field(form,'Módulo','input','module',l?.module||'Módulo 1',120);module.required=true;
 const title=field(form,'Título da aula','input','title',l?.title,160);title.required=true;
 const position=field(form,'Ordem da aula','input','position',l?.position||1);position.type='number';position.min=1;position.max=999;position.required=true;
 const content=field(form,'Texto da aula','textarea','body',l?.body,20000);content.rows=5;
 const video=field(form,'Link de vídeo do YouTube','input','video',l?.video_url,1000);video.type='url';video.placeholder='https://www.youtube.com/watch?v=…';
 let file;
 if(!l||l.state==='draft'&&!l.has_file){file=field(form,'Arquivo (PDF, Word ou PowerPoint, até 10 MB)','input','file');file.type='file';file.accept='.pdf,.doc,.docx,.ppt,.pptx';}
 else if(l.file_name)form.append(node('p','Arquivo vinculado: '+l.file_name));
 if(l?.file_name&&!l.has_file)form.append(node('p','Envio pendente: selecione o arquivo para concluir.'));
 const save=node('button','Salvar aula','action');save.type='submit';
 form.append(save,button('Cancelar',async()=>form.remove()));
 body.prepend(form);form.scrollIntoView({block:'nearest'});
 form.onsubmit=async e=>{e.preventDefault();if(!live()||!form.isConnected)return;save.disabled=true;msg.textContent='Salvando...';let id;
 try{
 const link=normalizeVideo(video.value),f=file?.files?.[0],type=f?trainingFileType(f):null;
 id=await rpc('save',{p_id:l?.id||null,p_revision:l?.revision??null,p_department:selected,p_course:course.value.trim(),p_module:module.value.trim(),p_title:title.value.trim(),p_position:Number(position.value),p_body:content.value,p_video:link,p_file:f?.name||l?.file_name||null});
 if(f){await guard();msg.textContent='Enviando arquivo...';const r=await db.upload(id+'/material',f,{contentType:type,upsert:false});if(r.error)throw Error('Aula salva como rascunho. O envio do arquivo falhou; edite a aula e tente novamente.');await guard();}
 await refresh();msg.textContent='Aula salva.';
 }catch(e){if(!live())return;if(id){try{await refresh();}catch{}}msg.textContent=e.message||'Não foi possível salvar.';save.disabled=false;}
 };
 }
 await refresh();if(live())status.textContent='';
}
