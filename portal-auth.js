(() => {
  "use strict";

  const el = id => document.getElementById(id);

  const client = window.supabase?.createClient(
    "https://vjctainlubvwtwbonwbu.supabase.co",
    "sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr"
  );

  let revision = 0;
  let signingIn = false;
  let signingOut = false;

  function clear() {
    el("portal-admin").hidden = true;
    el("portal-admin-locked").hidden = false;
    el("portal-signout").hidden = true;
  }

  function status(message) {
    el("portal-status").textContent = message;
  }

  function redirect(path) {
    window.location.replace(
      new URL(path, window.location.href).href
    );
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

      const [profile, access] = await Promise.all([
        client
          .from("perfis")
          .select("papel")
          .eq("user_id", user.id)
          .maybeSingle(),

        client.rpc("ibo_my_access_tier")
      ]);

      if (current !== revision) return;

      if (access.error || !access.data) {
        status(
          "Não foi possível validar seu acesso. " +
          "Entre novamente ou procure a Secretaria."
        );
        return;
      }

      const tier = access.data;

      const privileged = [
        "general",
        "admin"
      ].includes(tier);

      const allowed =
        privileged ||
        (
          tier === "common" &&
          !profile.error &&
          [
            "secretaria",
            "jornada",
            "lider"
          ].includes(profile.data?.papel)
        );

      el("portal-admin").hidden = !allowed;
      el("portal-admin-locked").hidden = allowed;

      if (allowed) {
        status(
          tier === "general"
            ? "Administrador geral"
            : tier === "admin"
              ? "Administrador"
              : "Acesso à Gestão disponível."
        );

        return;
      }

      const [
        member,
        legendPending,
        legendApproved
      ] = await Promise.all([
        client.rpc("ibo_member_link_status"),
        client.rpc("ibo_my_legend_profile_request"),
        client.rpc("ibo_my_legend_period")
      ]);

      if (current !== revision) return;

      if (
        member.error ||
        legendPending.error ||
        legendApproved.error
      ) {
        status(
          "Não foi possível consultar seu cadastro. " +
          "Tente novamente."
        );
        return;
      }

      const memberLinked =
        member.data === "linked";

      const memberPending =
        member.data === "pending";

      const legendHasRequest =
        Boolean(legendPending.data);

      const legendIsApproved =
        Array.isArray(legendApproved.data) &&
        legendApproved.data.length > 0;

      const journey =
        user.user_metadata?.registration_journey;

      if (journey === "legendario") {
        if (legendIsApproved && !legendHasRequest) {
          status("Cadastro de Legendário aprovado.");
          return;
        }

        status(
          legendHasRequest
            ? "Seu cadastro aguarda aprovação."
            : "Continue seu cadastro de Legendário."
        );

        redirect("./cadastro-legendario.html");
        return;
      }

      if (journey === "membro") {
        if (memberLinked) {
          status("Cadastro de membro aprovado.");
          return;
        }

        status(
          memberPending
            ? "Sua solicitação aguarda aprovação."
            : "Continue seu cadastro de membro."
        );

        redirect("./solicitar-acesso.html");
        return;
      }

      if (
        legendHasRequest &&
        !memberPending &&
        !memberLinked
      ) {
        status("Seu cadastro aguarda aprovação.");
        redirect("./cadastro-legendario.html");
        return;
      }

      if (
        memberPending &&
        !legendHasRequest &&
        !legendIsApproved
      ) {
        status("Sua solicitação aguarda aprovação.");
        redirect("./solicitar-acesso.html");
        return;
      }

      if (
        memberLinked ||
        legendIsApproved
      ) {
        status("Conta autenticada.");
        return;
      }

      if (
        memberPending ||
        legendHasRequest
      ) {
        status("Você possui solicitações em análise.");
        return;
      }

      status(
        "Seu cadastro ainda não foi concluído. " +
        "Selecione a área para continuar."
      );

      redirect("./cadastre-se.html");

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
