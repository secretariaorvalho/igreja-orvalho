// Reference model for UI previews/tests only. Server authorization is mandatory.
export const defaults = Object.freeze({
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
const extra = ["prayer.manage","church.agenda.manage","church.news.manage","church.events.manage","church.devotional.manage","access.manage"];
const known = new Set([...Object.values(defaults).flat().filter(p=>p!=="*"),...extra,"md","mx","ax","cd","nd","lx"]);
export function can(ctx, permission, profiles=defaults) {
 if(!known.has(permission)||ctx?.authenticated!==true||ctx?.blocked!==false)return false;
 // Reserved management operations never delegated via custom profiles.
 if(permission==="access.manage")return ctx.verifiedAdmin===true;
 if(permission.startsWith("member.")||permission==="prayer.mine")if(ctx.verifiedMember!==true)return false;
 if(permission==="legend.profile"&&ctx.verifiedLegend!==true)return false;
 if(ctx.verifiedAdmin===true)return true;
 const override=Object.hasOwn(ctx.overrides??{},permission)?ctx.overrides[permission]:"default";
 if(override==="deny")return false;
 const memberArea=permission.startsWith("church.")&& !permission.endsWith(".manage");
 const legendArea=permission.startsWith("legend.")&&!permission.endsWith(".manage")&&permission!=="legend.reports.read";
 if(memberArea&&ctx.verifiedMember!==true)return false;
 if(legendArea&&ctx.verifiedLegend!==true&&ctx.verifiedLegendManager!==true)return false;
 if(override==="allow")return true;
 if(override!=="default")return false;
 return (ctx.roles??[]).some(role=>{
   if(role==="administrador")return false;
   if(role==="membro"&&ctx.verifiedMember!==true)return false;
   if(role==="legendario"&&ctx.verifiedLegend!==true)return false;
   if(role==="gestor_legendarios"&&ctx.verifiedLegendManager!==true)return false;
   return Object.hasOwn(profiles,role)&&Array.isArray(profiles[role])&&profiles[role].includes(permission);
 });
}
