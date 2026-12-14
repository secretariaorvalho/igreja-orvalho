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
  legend:()=>call('ibo_my_legend'),
  tops:()=>call('ibo_my_served_tops'),
  addTop:({top,date,track,city,uf=null,country})=>call('ibo_add_served_top',{p_top:top,p_date:date,p_track:track,p_city:city,p_uf:uf,p_country:country}),
  prayer:()=>call('ibo_my_prayer'),
  memberBirthdays:n=>call('ibo_member_birthdays',{p_month:month(n)}),
  legendBirthdays:n=>call('ibo_legend_birthdays',{p_month:month(n)}),
  notifications:()=>call('ibo_my_notifications'),
  readNotification:id=>call('ibo_read_notification',{p_id:id})
 });
}
