// Network-only by design: no offline storage of member records or forms.
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", event => event.waitUntil(self.clients.claim()));
self.addEventListener("fetch", event => {
  const request = event.request;
  if (request.method !== "GET" || new URL(request.url).origin !== self.location.origin) return;
  const url=new URL(request.url);
  // Also bypass HTTP caches for executable assets and the release marker.
  if(request.mode!=="navigate"){
    if(/\.(?:m?js|css|webmanifest)$/.test(url.pathname)){
      event.respondWith(fetch(request,{cache:"no-store"}));
    }
    return;
  }
  if(/\/cadastre-se(?:\.html)?$/.test(url.pathname)){
    url.pathname=url.pathname.replace(/cadastre-se(?:\.html)?$/,"cadastro-ibo.html");
    event.respondWith(Promise.resolve(Response.redirect(url.href,302)));
    return;
  }
  if(/\/prayer-management(?:\.html)?$/.test(url.pathname)){
    url.pathname=url.pathname.replace(/prayer-management(?:\.html)?$/,"prayer-management-__IBO_RELEASE__.html");
    url.searchParams.set("v","__IBO_RELEASE__");
    event.respondWith(Promise.resolve(Response.redirect(url.href,302)));
    return;
  }
  event.respondWith(fetch(request, {cache:"no-store"}).catch(() => new Response('<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>IBO - Sem conexão</title><body style="font:18px system-ui;padding:24px"><h1>Sem conexão</h1><p>Conecte-se à internet para acessar o sistema com segurança.</p><p>Recarregue a página quando a conexão voltar.</p></body></html>', {status:503,headers:{"Content-Type":"text/html; charset=utf-8","Cache-Control":"no-store"}})));
});

// Push payloads deliberately contain no private member or prayer data.
self.addEventListener("push", event => {
  event.waitUntil((async () => {
    let data={};
    try { data=event.data?.json() || {}; } catch {}
    if(!data || typeof data!=="object") data={};
    const tag=typeof data.id==="string" && /^[a-zA-Z0-9_-]{1,80}$/.test(data.id) ? "ibo-"+data.id : "ibo-update";
    const messages={
      push_diagnostic:["Teste de notificações IBO","Seu aparelho recebeu esta notificação de teste."],
      agenda:["Bom dia, família IBO!","Confira a programação de hoje no aplicativo."],
      reminder:["Falta pouco!","Confira o próximo evento na agenda do IBO."],
      change:["Agenda atualizada","Confira as alterações na programação do IBO."],
      church_birthday:["Aniversariantes de hoje","Celebre com os irmãos que fazem aniversário hoje!"],
      legend_birthday:["Aniversariantes de hoje","Celebre com os Legendários que fazem aniversário hoje!"],
      church_devotional:["Novo devocional","Reserve um momento para a Palavra de Deus."],
      legend_devotional:["Novo devocional","Reserve um momento para a Palavra de Deus."],
      church_news:["Novo comunicado","Confira o novo comunicado da igreja."],
      legend_news:["Novo comunicado","Confira o novo comunicado dos Legendários."],
      church_prayer_reminder:["Já orou por alguém hoje?","Tem um nome na sua Rede de Oração! Acesse, ore e envie uma mensagem de carinho. Vamos cuidar uns dos outros!"],
      legend_prayer_reminder:["Já orou por alguém hoje?","Tem um nome na sua Rede de Oração! Acesse, ore e envie uma mensagem de carinho. Vamos cuidar uns dos outros!"]
    };
    const [fallbackTitle,fallbackBody]=Object.hasOwn(messages,data.kind)?messages[data.kind]:["IBO","Você tem uma nova atualização no aplicativo."];
    const eventMessage=data.kind==="agenda"||data.kind==="reminder";
    const title=eventMessage&&typeof data.title==="string"&&data.title.trim()?data.title.trim().slice(0,100):fallbackTitle;
    const body=eventMessage&&typeof data.body==="string"&&data.body.trim()?data.body.trim().slice(0,240):fallbackBody;
    await self.registration.showNotification(title,{body,tag,icon:"./icon-192.png",data:{destination:data.kind==="church_prayer_reminder"?"area-membro.html?section=prayer":data.kind==="legend_prayer_reminder"?"area-legendario.html?section=prayer":data.kind==="church_devotional"?"area-membro.html?section=devotionals":data.kind==="legend_devotional"?"area-legendario.html?section=devotionals":data.kind==="church_news"?"area-membro.html?section=announcements":data.kind==="legend_news"?"area-legendario.html?section=announcements":data.kind==="church_birthday"?"area-membro.html?section=memberBirthdays":data.kind==="legend_birthday"?"area-legendario.html?section=legendBirthdays":eventMessage||data.kind==="change"?(data.audience==="legend"?"area-legendario.html?section=events":"area-membro.html?section=events")+(typeof data.eventId==="string"&&/^[1-9][0-9]{0,18}$/.test(data.eventId)?"&event="+data.eventId:""):"portal.html"}});
  })());
});
self.addEventListener("notificationclick", event => {
  event.notification.close();
  event.waitUntil((async () => {
    const allowed=["area-membro.html?section=prayer","area-legendario.html?section=prayer","portal.html","area-membro.html?section=events","area-legendario.html?section=events","area-membro.html?section=memberBirthdays","area-legendario.html?section=legendBirthdays","area-membro.html?section=devotionals","area-legendario.html?section=devotionals","area-membro.html?section=announcements","area-legendario.html?section=announcements"];
    const destination=event.notification.data?.destination;
    const url=new URL((allowed.includes(destination)||(typeof destination==="string"&&/^area-(membro|legendario)\.html\?section=events&event=[1-9][0-9]{0,18}$/.test(destination)))?destination:"portal.html",self.registration.scope).href;
    const windows=await self.clients.matchAll({type:"window",includeUncontrolled:true});
    const existing=windows.find(c=>c.url===url);
    if(existing) return existing.focus();
    return self.clients.openWindow(url);
  })());
});
