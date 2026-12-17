// Public configuration only. No VAPID private key in browser.
export function supportsPush(){return globalThis.isSecureContext && "serviceWorker" in navigator && "PushManager" in globalThis && "Notification" in globalThis;}
export function decodePublicKey(value){
 if(typeof value!=="string" || !/^[A-Za-z0-9_-]{87}$/.test(value))throw Error("Chave pública indisponível");
 const bytes=Uint8Array.from(atob(value.replace(/-/g,"+").replace(/_/g,"/")+"="),c=>c.charCodeAt(0));
 if(bytes.length!==65 || bytes[0]!==4)throw Error("Chave pública inválida");
 return bytes;
}
export async function enablePush(client,publicKey){
 if(!supportsPush())throw Error("Dispositivo sem suporte");
 const key=decodePublicKey(publicKey);
 // Permission requested synchronously from user's explicit click.
 const permission=await Notification.requestPermission();
 if(permission!=="granted")throw Error("Permissão não concedida");
 const {data,error}=await client.auth.getUser();
 if(error||!data?.user)throw Error("Entre na sua conta");
 const reg=await navigator.serviceWorker.getRegistration();
 if(!reg?.active)throw Error("Reabra o aplicativo");
 let sub=await reg.pushManager.getSubscription();
 const created=!sub;
 if(!sub)sub=await reg.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:key});
 try{
 const s=sub.toJSON();
 const verify=await client.auth.getUser();
 if(verify.error||verify.data?.user?.id!==data.user.id)throw Error("Sessão alterada");
 const result=await client.rpc("ibo_register_push_device",{p_endpoint:s.endpoint,p_key:s.keys.p256dh,p_auth:s.keys.auth});
 const after=await client.auth.getUser();
 if(result.error||result.data!==true||after.error||after.data?.user?.id!==data.user.id)throw Error("Cadastro não concluído");
 return true;
 }catch(e){if(created)await sub.unsubscribe().catch(()=>{});throw e;}
}
export async function disablePush(client){
 const reg=await navigator.serviceWorker.getRegistration();
 const sub=await reg?.pushManager.getSubscription();
 if(!sub)return true;
 // Browser unsubscribe stops deliveries even if backend removal fails.
 if(!await sub.unsubscribe())throw Error("Não foi possível desativar");
 const result=await client.rpc("ibo_remove_push_device",{p_endpoint:sub.endpoint});
 if(result.error)throw Error("Dispositivo desativado; limpeza no servidor pendente");
 return true;
}

export async function pushEnabled(){if(!supportsPush())return false;const reg=await navigator.serviceWorker.getRegistration();return Notification.permission==="granted" && !!(await reg?.pushManager?.getSubscription());}

export async function devicePushStatus(client,test=false){if(!supportsPush()||Notification.permission!=="granted")return {registered:false};const reg=await navigator.serviceWorker.getRegistration();const sub=await reg?.pushManager.getSubscription();if(!sub)return {registered:false};const before=await client.auth.getUser();if(before.error||!before.data?.user?.id)throw Error("Sessão inválida");const r=await client.rpc("ibo_my_push_status",{p_endpoint:sub.endpoint,p_test:test});const after=await client.auth.getUser();if(r.error||after.error||after.data?.user?.id!==before.data.user.id)throw Error("Diagnóstico indisponível");return r.data;}
