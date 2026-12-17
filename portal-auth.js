(() => {
  "use strict";

  const el = id => document.getElementById(id);

  const client = window.supabase?.createClient(
    "https://vjctainlubvwtwbonwbu.supabase.co",
    "sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr"
  );

  const REDIRECT_PREFIX = "ibo-redirect:";

  let revision = 0;
  let signingIn = false;
  let signingOut = false;

  function clear() {
    el("portal-admin").hidden = true;
    el("portal-admin-locked").hidden = false;
    el("portal-signout").hidden = true;

    const next = el("portal-continue");
    if (next) next.hidden = true;
  }

  function status(message) {
    el("portal-status").textContent = message;
  }

  function redirect(path) {
    window.location.replace(
      new URL(path, window.location.href).href
    );
  }

  // O redirecionamento automático acontece uma vez por sessão do navegador.
  // Quem volta ao portal pelo link "Portal" vê o estado e o botão
  // "Continuar cadastro", pode sair da conta e não fica preso em loop.
  function redirectKey(userId) {
    return REDIRECT_PREFIX + userId;
  }

  function alreadyRedirected(userId, path) {
    try {
      return sessionStorage.getItem(redirectKey(userId)) === path;
    } catch {
      return false;
    }
  }

  function rememberRedirect(userId, path) {
    try {
      sessionStorage.setItem(redirectKey(userId), path);
    } catch {
      // Sem armazenamento, o botão "Continuar cadastro" continua disponível.
    }
  }

  function forgetRedirects() {
    try {
      for (let i = sessionStorage.length - 1; i >= 0; i--) {
        const key = sessionStorage.key(i);

        if (key && key.startsWith(REDIRECT_PREFIX)) {
          sessionStorage.removeItem(key);
        }
      }
    } catch {
      // Nada a limpar.
    }
  }

  // A jornada vem do servidor. O metadado do navegador só ajuda a escolher
  // a página para contas antigas e nunca decide permissões.
  function destination(state, user) {
    const journey =
      state.journey ||
      user.user_metadata?.registration_journey;

    if (journey === "legendario") {
      return "./cadastro-legendario.html";
    }

    if (journey === "membro") {
      return "./solicitar-acesso.html";
    }

    return "./cadastro-ibo.html";
  }

  async function refresh() {
    if (signingOut) return;

    const current = ++revision;

    clear();
    status("Verificando acesso...");

    try {
      if (!client) throw Error("client");

      const { data, error } = await client.auth.getUser();

      if (current !== revision) return;

      if (error || !data?.user) {
        el("portal-login").hidden = false;
        status("Entre com sua conta para continuar.");
        return;
      }

      const user = data.user;

      el("portal-login").hidden = true;
      el("portal-signout").hidden = false;

      const registration =
        await client.rpc("ibo_registration_state");

      if (current !== revision) return;

      if (registration.error || !registration.data) {
        status(
          "Não foi possível validar seu acesso. " +
          "Entre novamente ou procure a Secretaria."
        );
        return;
      }

      const state = registration.data;

      if (state.blocked) {
        status(
          "Seu acesso está indisponível. " +
          "Procure a Secretaria."
        );
        return;
      }

      const tier = state.tier;

      const privileged = [
        "general",
        "admin"
      ].includes(tier);

      const allowed =
        privileged ||
        (
          tier === "common" &&
          [
            "secretaria",
            "jornada",
            "lider"
          ].includes(state.legacy_role)
        );

      el("portal-admin").hidden = !allowed;
      el("portal-admin-locked").hidden = allowed;

      if (allowed) {
        forgetRedirects();

        status(
          tier === "general"
            ? "Administrador geral"
            : tier === "admin"
              ? "Administrador"
              : "Acesso à Gestão disponível."
        );

        return;
      }

      if (state.state === "approved") {
        forgetRedirects();
        status("Conta autenticada.");
        return;
      }

      const target = destination(state, user);
      const next = el("portal-continue");

      if (next) {
        next.href = target;
        next.hidden = false;
      }

      if (state.state === "pending") {
        status(
          "Seu cadastro foi enviado e aguarda aprovação."
        );
      } else {
        status(
          "Seu cadastro ainda não foi concluído. " +
          "Continue de onde parou."
        );
      }

      if (alreadyRedirected(user.id, target)) {
        return;
      }

      rememberRedirect(user.id, target);
      redirect(target);

    } catch {
      if (current !== revision) return;

      clear();

      status(
        "Não foi possível verificar as permissões. " +
        "Tente novamente."
      );

      el("portal-login").hidden = false;
    }
  }

  el("portal-login").addEventListener(
    "submit",
    async e => {
      e.preventDefault();

      if (signingIn || signingOut) return;

      signingIn = true;

      const button = el("portal-enter");
      button.disabled = true;

      try {
        if (!client) throw Error("client");

        const { error } =
          await client.auth.signInWithPassword({
            email: el("portal-email").value.trim(),
            password: el("portal-password").value
          });

        if (error) throw error;

        // Um novo login sempre pode redirecionar de novo.
        forgetRedirects();

        await refresh();

      } catch {
        status(
          "Não foi possível entrar. " +
          "Confira seu e-mail e sua senha."
        );

      } finally {
        el("portal-password").value = "";
        button.disabled = false;
        signingIn = false;
      }
    }
  );

  el("portal-signout").addEventListener(
    "click",
    async () => {
      if (signingOut) return;

      signingOut = true;
      ++revision;

      clear();

      try {
        try {
          if ("serviceWorker" in navigator) {
            const reg =
              await navigator.serviceWorker
                .getRegistration();

            const sub =
              await reg?.pushManager
                ?.getSubscription();

            if (sub) {
              const endpoint = sub.endpoint;

              if (!await sub.unsubscribe()) {
                throw Error("push unsubscribe");
              }

              await client.rpc(
                "ibo_remove_push_device",
                { p_endpoint: endpoint }
              ).catch(() => {});
            }
          }
        } catch {
          // Notificações não impedem a saída.
        }

        const { error } =
          await client.auth.signOut({
            scope: "local"
          });

        if (error) throw error;

        forgetRedirects();

        signingOut = false;
        await refresh();

      } catch {
        status(
          "Não foi possível sair. Tente novamente."
        );

        el("portal-signout").hidden = false;

      } finally {
        signingOut = false;
      }
    }
  );

  if (client) {
    client.auth.onAuthStateChange(event => {
      if (signingIn || signingOut) return;

      if (
        event === "SIGNED_OUT" ||
        event === "SIGNED_IN"
      ) {
        setTimeout(refresh, 0);
      }
    });
  }

  window.addEventListener("pageshow", refresh);

})();
