(() => {
  "use strict";
  const el = id => document.getElementById(id);
  const client = window.supabase?.createClient("https://vjctainlubvwtwbonwbu.supabase.co", "sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr");
  let revision = 0;
  function clear() {
    el("portal-admin").hidden = true;
    el("portal-admin-locked").hidden = false;
    el("portal-admin-requests").hidden = true;
    el("portal-signout").hidden = true;
  }
  async function refresh() {
    const current = ++revision;
    clear();
    el("portal-status").textContent = "Verificando acesso...";
    try {
      if (!client) throw Error("client");
      const {data, error} = await client.auth.getUser();
      if (current !== revision) return;
      if (error || !data?.user) {
        el("portal-login").hidden = false;
        el("portal-status").textContent = "Entre com sua conta para consultar seus acessos.";
        return;
      }
      el("portal-login").hidden = true;
      el("portal-signout").hidden = false;
      const [result,tierResult] = await Promise.all([client.from("perfis").select("papel").eq("user_id", data.user.id).maybeSingle(),client.rpc("ibo_my_access_tier")]);
      if (current !== revision) return;
      const tier = tierResult.error ? null : tierResult.data;
      const privileged = ["general","admin"].includes(tier);
      const allowed = privileged || (tier === "common" && !result.error && ["secretaria","jornada","lider"].includes(result.data?.papel));
      el("portal-admin").hidden = !allowed;
      el("portal-admin-locked").hidden = allowed;
      el("portal-admin-requests").hidden = !privileged;
      el("portal-status").textContent = tier === "general" ? "Administrador geral" : tier === "admin" ? "Administrador" : allowed ? "Acesso à Gestão disponível." : "Conta autenticada.";
    } catch {
      if (current !== revision) return;
      clear();
      el("portal-status").textContent = "Não foi possível verificar as permissões. Tente novamente.";
      el("portal-login").hidden = false;
    }
  }
  el("portal-login").addEventListener("submit", async e => {
    e.preventDefault();
    const button = el("portal-enter");
    button.disabled = true;
    try {
      if (!client) throw Error("client");
      const {error} = await client.auth.signInWithPassword({email:el("portal-email").value.trim(),password:el("portal-password").value});
      if (error) throw error;
      await refresh();
    } catch { el("portal-status").textContent = "Não foi possível entrar. Confira os dados e tente novamente."; }
    finally { el("portal-password").value = ""; button.disabled = false; }
  });
  el("portal-signout").addEventListener("click", async () => {
    ++revision; clear();
    try {
      // Stop deliveries to a shared device before ending the session.
      try { if ("serviceWorker" in navigator) {
        const reg = await navigator.serviceWorker.getRegistration();
        const sub = await reg?.pushManager?.getSubscription();
        if(sub){ const endpoint=sub.endpoint; if(!await sub.unsubscribe()) throw Error("push unsubscribe"); await client.rpc("ibo_remove_push_device",{p_endpoint:endpoint}).catch(()=>{}); }
      }
      } catch { /* Push must not prevent logout. */ }
      const {error} = await client.auth.signOut({scope:"local"});
      if(error) throw error;
      await refresh();
    } catch { el("portal-status").textContent = "Não foi possível sair. Tente novamente."; el("portal-signout").hidden = false; }
  });
  if (client) client.auth.onAuthStateChange(event => { if (event === "SIGNED_OUT" || event === "SIGNED_IN") setTimeout(refresh,0); });
  window.addEventListener("pageshow", refresh);
})();
