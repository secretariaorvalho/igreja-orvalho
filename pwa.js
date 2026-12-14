(() => {
  if ("serviceWorker" in navigator && window.isSecureContext) {
    window.addEventListener("load", () => {
      navigator.serviceWorker.register("./sw.js").catch(err => console.warn("IBO: instalação indisponível", err.name));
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
