// Inject a Supabase client; no credentials or data caching here.
// Disabled unless explicitly enabled by deployment configuration.
export function createIboApi(client,{enabled=false}={}){
 async function call(name,args={}){
  if(!enabled) throw new Error('Módulo ainda não habilitado.');
  if(!client?.auth?.getUser || !client?.rpc) throw new Error('Serviço indisponível.');
  const {data:user,error:authError}=await client.auth.getUser();
  if(authError || !user?.user?.id) throw new Error('Entre novamente para continuar.');
  const {data,error}=await client.rpc(name,args);
  if(error) throw new Error('Não foi possível concluir a solicitação.');
  const {data:current,error:sessionError}=await client.auth.getUser();
  if(sessionError || current?.user?.id!==user.user.id) throw new Error('Sessão alterada.');
  return data;
 }
 const month=n=>{if(!Number.isInteger(n)||n<1||n>12)throw new Error('Mês inválido.');return n;};
 return Object.freeze({
  member:()=>call('ibo_my_member'),
  legend:()=>call('ibo_my_legend_period'),
  tops:()=>call('ibo_my_served_top_roles'),
  addTop:({top,date,endDate,track,city,uf=null,country,servedRoles})=>call('ibo_add_served_top_roles',{p_top:top,p_date:date,p_end_date:endDate,p_track:track,p_city:city,p_uf:uf,p_country:country,p_roles:servedRoles}),
  editTop:(id,{top,date,endDate,track,city,uf=null,country,servedRoles})=>call('ibo_edit_served_top',{p_id:id,p_top:top,p_date:date,p_end_date:endDate,p_track:track,p_city:city,p_uf:uf,p_country:country,p_roles:servedRoles}),
  deleteTop:id=>call('ibo_delete_served_top',{p_id:id}),
  prayer:()=>call('ibo_my_prayer'),
  legendPrayer:()=>call('ibo_legend_my_prayer'),
  memberBirthdays:n=>call('ibo_member_birthdays',{p_month:month(n)}),
  legendBirthdays:n=>call('ibo_legend_birthdays',{p_month:month(n)}),
  notifications:()=>call('ibo_my_notifications'),
  readNotification:id=>call('ibo_read_notification',{p_id:id}),
  content:(audience,kind)=>{if(!['church','legend'].includes(audience)||!['event','announcement','devotional'].includes(kind))throw Error('Filtro inválido.');return call('ibo_list_content',{p_audience:audience,p_kind:kind});},
  registerEvent:(id,cancel=false)=>call('ibo_register_event',{p_id:id,p_cancel:cancel}),
  directAdmin:({target,action,reason})=>call('ibo_direct_admin_decision',{p_target:target,p_action:action,p_reason:reason}),
  adminRequests:()=>call('ibo_list_admin_requests'),
  requestAdmin:({target,action,reason})=>call('ibo_request_admin',{p_target:target,p_action:action,p_reason:reason}),
  decideAdmin:({id,approve,reason})=>call('ibo_decide_admin',{p_id:id,p_approve:approve,p_reason:reason})
 });
}
