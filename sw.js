// Network-only by design: no offline storage of member records or forms.
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", event => event.waitUntil(self.clients.claim()));
self.addEventListener("fetch", event => {
  const request = event.request;
  if (request.method !== "GET" || request.mode !== "navigate" || new URL(request.url).origin !== self.location.origin) return;
  event.respondWith(fetch(request, {cache:"no-store"}).catch(() => new Response('<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>IBO - Sem conexão</title><body style="font:18px system-ui;padding:24px"><h1>Sem conexão</h1><p>Conecte-se à internet para acessar o sistema com segurança.</p><p>Recarregue a página quando a conexão voltar.</p></body></html>', {status:503,headers:{"Content-Type":"text/html; charset=utf-8","Cache-Control":"no-store"}})));
});
