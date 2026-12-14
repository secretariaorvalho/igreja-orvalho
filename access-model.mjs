// Reference model for UI previews/tests only. Server authorization is mandatory.
export const defaults = Object.freeze({
  "administrador_geral": ["*"],
  "administrador": [
    "*"
  ],
  "secretaria": [
    "mv",
    "mc",
    "me",
    "ma",
    "vv",
    "ve",
    "vt",
    "av",
    "cv",
    "ce",
    "nv",
    "np",
    "ev"
  ],
  "jornada": [
    "mv",
    "mc",
    "me",
    "vv",
    "ve",
    "vt",
    "vd",
    "av",
    "nv"
  ],
  "lider": [
    "mv",
    "av",
    "cv"
  ],
  "membro": [
    "member.profile",
    "member.update.request",
    "church.agenda.read",
    "church.birthdays.read",
    "member.cell",
    "member.ministries",
    "church.news.read",
    "church.events.enroll",
    "church.devotional.read",
    "prayer.mine"
  ],
  "legendario": [
    "legend.profile",
    "legend.agenda.read",
    "legend.birthdays.read",
    "legend.news.read",
    "legend.events.enroll",
    "legend.team.read"
  ],
  "gestor_legendarios": [
    "legend.people.manage",
    "legend.agenda.manage",
    "legend.birthdays.read",
    "legend.news.manage",
    "legend.events.manage",
    "legend.team.manage",
    "legend.reports.read"
  ]
});
const extra = ["prayer.manage","church.agenda.manage","church.news.manage","church.events.manage","church.devotional.manage","access.manage","access.privileged"];
const known = new Set([...Object.values(defaults).flat().filter(p=>p!=="*"),...extra,"md","mx","ax","cd","nd","lx"]);
export function can(ctx, permission, profiles=defaults) {
 if(!known.has(permission)||ctx?.authenticated!==true||ctx?.blocked!==false)return false;
 // Reserved management operations never delegated via custom profiles.
 if(permission==="access.manage")return ctx.verifiedAdmin===true||ctx.verifiedGeneralAdmin===true;
 if(permission==="access.privileged")return ctx.verifiedGeneralAdmin===true;
 if(permission.startsWith("member.")||permission==="prayer.mine")if(ctx.verifiedMember!==true)return false;
 if(permission==="legend.profile"&&ctx.verifiedLegend!==true)return false;
 if(ctx.verifiedAdmin===true||ctx.verifiedGeneralAdmin===true)return true;
 const override=Object.hasOwn(ctx.overrides??{},permission)?ctx.overrides[permission]:"default";
 if(override==="deny")return false;
 const memberArea=permission.startsWith("church.")&& !permission.endsWith(".manage");
 const legendArea=permission.startsWith("legend.")&&!permission.endsWith(".manage")&&permission!=="legend.reports.read";
 if(memberArea&&ctx.verifiedMember!==true)return false;
 if(legendArea&&ctx.verifiedLegend!==true&&ctx.verifiedLegendManager!==true)return false;
 if(override==="allow")return true;
 if(override!=="default")return false;
 return (ctx.roles??[]).some(role=>{
   if(role==="administrador"||role==="administrador_geral")return false;
   if(role==="membro"&&ctx.verifiedMember!==true)return false;
   if(role==="legendario"&&ctx.verifiedLegend!==true)return false;
   if(role==="gestor_legendarios"&&ctx.verifiedLegendManager!==true)return false;
   return Object.hasOwn(profiles,role)&&Array.isArray(profiles[role])&&profiles[role].includes(permission);
 });
}

// All actor/target facts and activeGeneralCount must originate on the server.
// Reference only; production must enforce this atomically across all mutation paths.
export function canManageAccount(actor,target,action,{activeGeneralCount,proposedTier}={}){
 if(!can(actor,"access.manage")||!actor.id||!target?.id||actor.id===target.id)return false;
 const valid=["common","admin","general"];
 if(!valid.includes(target.tier)||!["edit","block","unblock","revoke","assignTier","delete"].includes(action))return false;
 if(action==="assignTier"&&!valid.includes(proposedTier))return false;
 if(actor.verifiedGeneralAdmin!==true)return target.tier==="common"&&(action!=="assignTier"||proposedTier==="common");
 const removesGeneral=target.tier==="general"&&(["block","revoke","delete"].includes(action)||(action==="assignTier"&&proposedTier!=="general"));
 if(removesGeneral&&(!Number.isInteger(activeGeneralCount)||activeGeneralCount<2))return false;
 return true;
}
