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
      const result = await client.from("perfis").select("papel").eq("user_id", data.user.id).maybeSingle();
      if (current !== revision) return;
      const allowed = !result.error && ["admin","secretaria","jornada","lider"].includes(result.data?.papel);
      el("portal-admin").hidden = !allowed;
      el("portal-admin-locked").hidden = allowed;
      el("portal-admin-requests").hidden = !!result.error || result.data?.papel !== "admin";
      el("portal-status").textContent = allowed ? "Acesso administrativo disponível. Novas áreas em desenvolvimento." : "Conta autenticada. Nenhuma área operacional disponível no portal.";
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
      const {error} = await client.auth.signOut({scope:"local"});
      if(error) throw error;
      await refresh();
    } catch { el("portal-status").textContent = "Não foi possível sair. Tente novamente."; el("portal-signout").hidden = false; }
  });
  if (client) client.auth.onAuthStateChange(event => { if (event === "SIGNED_OUT" || event === "SIGNED_IN") setTimeout(refresh,0); });
  window.addEventListener("pageshow", refresh);
})();
