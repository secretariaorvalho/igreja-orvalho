// Reference only: recipient selection and identity must be verified by server; never accept client-created events in production.
function factory(){
const templates=Object.freeze({admin_request:["admin","Solicitação administrativa","Há uma solicitação aguardando análise."],admin_decision:["admin","Decisão administrativa","Uma solicitação sua foi analisada."],prayer_changed:["member","Rede de Oração","Consulte sua rede de oração atualizada."],church_news:["member","Comunicado","Há um novo comunicado da igreja."],church_event:["member","Agenda e eventos","Consulte as novidades da agenda."],legend_news:["legend","Comunicado Legendários","Há um novo comunicado do grupo."],legend_event:["legend","Agenda Legendários","Consulte os próximos encontros."],personal:["personal","Aviso individual","Há um novo aviso para você."]});
function create({id,recipientId,eventId,type,createdAt}){
if(!Object.hasOwn(templates,type)||![id,recipientId,eventId,createdAt].every(x=>typeof x==="string"&&x.trim()))throw Error("Notificação inválida");
const [area,title,message]=templates[type];return {id,recipientId,eventId,type,area,title,message,createdAt,readAt:null};
}
function inbox(actor,rows){if(actor?.authenticated!==true||actor.blocked!==false||typeof actor.id!=="string"||!actor.id)return [];return rows.filter(n=>n.recipientId===actor.id&&(n.area==="personal"||(n.type==="admin_request"?actor.verifiedGeneralAdmin===true:n.area==="admin"?actor.verifiedAdmin===true||actor.verifiedGeneralAdmin===true:n.area==="member"?actor.verifiedMember===true:n.area==="legend"?actor.verifiedLegend===true||actor.verifiedLegendManager===true:false))).sort((a,b)=>b.createdAt.localeCompare(a.createdAt))}
function read(actor,rows,id,now){if(!inbox(actor,rows).some(n=>n.id===id)||typeof now!=="string"||!now.trim())throw Error("Acesso negado");return rows.map(n=>n.id===id&&n.recipientId===actor.id?{...n,readAt:n.readAt??now}:n)}
function append(rows,n){if(rows.some(x=>x.recipientId===n.recipientId&&x.eventId===n.eventId&&x.type===n.type))return rows;if(rows.some(x=>x.id===n.id))throw Error("Identificador duplicado");return [...rows,n]}
return {create,inbox,read,append};
}
export const {create,inbox,read,append}=factory();
