// Reference only. Inputs must be server-verified; approval and tierChange must commit atomically.
import {can} from "./access-model.mjs";
function factory(can){
function eligible(actor,target,action){
return can(actor,"access.manage")&&typeof actor.id==="string"&&!!actor.id&&typeof target?.id==="string"&&!!target.id&&actor.id!==target.id&&target.blocked===false&&((action==="appoint"&&target.tier==="common")||(action==="revoke"&&target.tier==="admin"));
}
function submit(actor,target,action,reason,existing,id,now){
if(!eligible(actor,target,action)||typeof reason!=="string"||!reason.trim()||reason.length>1000||typeof id!=="string"||!id||existing.some(r=>r.id===id||(r.targetId===target.id&&r.status==="pending")))throw Error("Solicitação inválida ou duplicada");
return {id,requesterId:actor.id,targetId:target.id,action,reason:reason.trim(),status:"pending",createdAt:now,expectedTier:target.tier,expectedVersion:target.version};
}
function decide(actor,request,requester,target,decision,reason,now){
if(!can(actor,"access.privileged")||!actor.id||actor.id===request.requesterId||actor.id===request.targetId||request.status!=="pending"||!["approve","reject"].includes(decision)||typeof reason!=="string"||!reason.trim()||reason.length>1000)throw Error("Decisão não autorizada");
if(target?.id!==request.targetId||requester?.id!==request.requesterId)throw Error("Identidade divergente");
if(decision==="approve"&&(!eligible(requester,target,request.action)||target.tier!==request.expectedTier||target.version!==request.expectedVersion))throw Error("Solicitação desatualizada");
return {request:{...request,status:decision==="approve"?"approved":"rejected",decidedBy:actor.id,decidedAt:now,decisionReason:reason.trim()},tierChange:decision==="approve"?{targetId:target.id,from:target.tier,to:request.action==="appoint"?"admin":"common",expectedVersion:target.version}:null};
}
function visible(actor,requests){return can(actor,"access.manage")?requests.filter(r=>can(actor,"access.privileged")||r.requesterId===actor.id):[]}
return {submit,decide,visible};
}
export const {submit,decide,visible}=factory(can);
