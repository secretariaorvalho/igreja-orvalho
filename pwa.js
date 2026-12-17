(() => {
  if ("serviceWorker" in navigator && window.isSecureContext) {
    window.addEventListener("load", () => {
      navigator.serviceWorker.register("./sw.js",{updateViaCache:"none"}).then(r=>r.update()).catch(err => console.warn("IBO: instalação indisponível", err.name));
    });
  }
})();

(() => {
 let pending=null;
 const installed=()=>matchMedia("(display-mode: standalone)").matches || navigator.standalone===true;
 window.addEventListener("beforeinstallprompt",e=>{e.preventDefault();pending=e;});
 window.addEventListener("DOMContentLoaded",()=>{
 const button=document.getElementById("ibo-install"), hint=document.getElementById("ibo-install-hint");
 if(!button || !hint)return;
 const refresh=()=>{button.hidden=installed();if(installed())hint.textContent="";};
 refresh();
 window.addEventListener("appinstalled",()=>{pending=null;button.hidden=true;hint.textContent="Aplicativo instalado.";});
 button.addEventListener("click",async()=>{
 if(installed()){refresh();return;}
 if(pending){const prompt=pending;pending=null;try{await prompt.prompt();const choice=await prompt.userChoice;hint.textContent=choice.outcome==="accepted"?"Instalação solicitada.":"Você pode instalar quando desejar.";}catch{hint.textContent="Use o menu do navegador para instalar.";}return;}
 const ios=/iPad|iPhone|iPod/.test(navigator.userAgent)||(navigator.platform==="MacIntel"&&navigator.maxTouchPoints>1);
 hint.textContent=ios?"No Safari, toque em Compartilhar e em Adicionar à Tela de Início.":"No menu do navegador, escolha Instalar aplicativo ou Adicionar à tela inicial.";
 });
 });
})();

/* Release marker is generated from the deployed commit. No private data is cached. */
(()=>{let baseline=document.querySelector('meta[name="ibo-release"]')?.content||null,banner=null,busy=false;const url=new URL('./release.js',document.baseURI);async function version(){const fresh=new URL(url);fresh.searchParams.set('check',String(Date.now()));const r=await fetch(fresh,{cache:'no-store'});if(!r.ok)throw Error();const t=await r.text();const m=t.match(/^\/\* IBO release: ([a-f0-9]{7,64}) \*\//);if(!m)throw Error();return m[1];}
async function refreshPage(){try{const r=await navigator.serviceWorker?.getRegistration();await r?.update();}catch{}const target=new URL(location.href);if(/\/prayer-management-(?:v2|[a-f0-9]{7,64})(?:\.html)?$/.test(target.pathname))target.pathname=target.pathname.replace(/prayer-management-(?:v2|[a-f0-9]{7,64})(?:\.html)?$/,'prayer-management.html');target.searchParams.set('v',Date.now().toString());location.replace(target.href);}
function show(){if(banner)return;banner=document.createElement('aside');banner.setAttribute('role','status');banner.style.cssText='position:fixed;bottom:16px;left:16px;right:16px;max-width:440px;margin:auto;padding:16px;z-index:99999;background:#092f40;color:#fff;border:1px solid #81d9e8;border-radius:14px;box-shadow:0 8px 32px #0008;font:15px system-ui';const title=document.createElement('strong');title.textContent='Nova versão disponível';const desc=document.createElement('p');desc.textContent='Salve suas alterações antes de atualizar.';desc.style.color='#c7dce5';const update=document.createElement('button');update.type='button';update.textContent='Atualizar agora';update.style.cssText='padding:10px 15px;background:#ff902e;color:#111;border:0;border-radius:8px;font:inherit;font-weight:700';update.onclick=()=>{if(confirm('Recarregar o aplicativo? Alterações não salvas serão perdidas.')){refreshPage();}};const later=document.createElement('button');later.type='button';later.textContent='Mais tarde';later.style.cssText='padding:10px;background:transparent;color:#fff;border:0;font:inherit';later.onclick=()=>{banner.remove();banner=null;};banner.append(title,desc,update,later);document.body.append(banner);}
async function check(){if(busy||document.hidden)return;busy=true;try{const next=await version();if(!baseline){show();return;}if(next!==baseline)show();}catch{}finally{busy=false;}}
window.addEventListener('pageshow',check);document.addEventListener('visibilitychange',check);window.addEventListener('online',check);setInterval(check,30000);window.addEventListener('focus',check);check();})();

window.addEventListener('DOMContentLoaded',()=>{const b=document.createElement('button');b.type='button';b.textContent='Atualizar aplicativo';b.style.cssText='display:block;margin:16px auto;padding:10px 16px;border:1px solid #81d9e8;border-radius:8px;color:#fff;background:#092f40;font:14px system-ui';b.onclick=()=>{if(!confirm('Atualizar o aplicativo? Salve alterações antes de continuar.'))return;const target=new URL(location.href);if(/\/prayer-management-(?:v2|[a-f0-9]{7,64})(?:\.html)?$/.test(target.pathname))target.pathname=target.pathname.replace(/prayer-management-(?:v2|[a-f0-9]{7,64})(?:\.html)?$/,'prayer-management.html');target.searchParams.set('v',Date.now().toString());location.replace(target.href);};document.body.append(b);});
