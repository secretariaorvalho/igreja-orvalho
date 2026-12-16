/* Troca de senha: "Alterar minha senha" (voluntária) e troca obrigatória após redefinição administrativa.
   A obrigatoriedade é imposta no banco (ibo_next.password_flags); esta tela apenas conduz o usuário. */
(function () {
  'use strict';
  var URL_ = 'https://vjctainlubvwtwbonwbu.supabase.co';
  var KEY = 'sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr';
  var client = null, dialog = null, forced = false;

  function getClient() {
    if (client) return client;
    if (!window.supabase || typeof window.supabase.createClient !== 'function') return null;
    client = window.supabase.createClient(URL_, KEY);
    return client;
  }

  function css() {
    if (document.getElementById('ibo-pw-css')) return;
    var s = document.createElement('style');
    s.id = 'ibo-pw-css';
    s.textContent = '.ibo-pw-overlay{position:fixed;inset:0;z-index:99999;background:rgba(2,12,18,.86);display:grid;place-items:center;padding:16px;font-family:system-ui,sans-serif}' +
      '.ibo-pw-box{width:min(420px,100%);background:#0b2a37;color:#f1f8fc;border:1px solid #2c6272;border-radius:14px;padding:20px;display:grid;gap:10px;box-sizing:border-box}' +
      '.ibo-pw-box h2{margin:0;font-size:20px}.ibo-pw-box p{margin:0;font-size:14px;line-height:1.4;color:#c4dde5}' +
      '.ibo-pw-box label{display:grid;gap:4px;font-size:13px}.ibo-pw-box input{min-height:42px;border-radius:8px;border:1px solid #78a4af;background:#082631;color:#f1f8fc;padding:8px 10px;font:inherit;width:100%;box-sizing:border-box}' +
      '.ibo-pw-actions{display:flex;gap:8px;justify-content:flex-end;flex-wrap:wrap;margin-top:4px}.ibo-pw-actions button{min-height:42px;border-radius:9px;border:1px solid #78a4af;background:transparent;color:#f1f8fc;padding:8px 14px;font:inherit;cursor:pointer}' +
      '.ibo-pw-actions button[type=submit]{background:#ff9c4a;border-color:#ff9c4a;color:#1b1209;font-weight:700}.ibo-pw-actions button:disabled{opacity:.6;cursor:wait}' +
      '.ibo-pw-msg{min-height:18px;font-size:13px;color:#ffb3b3}.ibo-pw-msg.ok{color:#9ee6b4}' +
      '.ibo-pw-link{background:none;border:1px solid currentColor;color:inherit;border-radius:8px;padding:6px 10px;font:inherit;font-size:12px;cursor:pointer;margin-top:8px;opacity:.9}';
    document.head.appendChild(s);
  }

  function close() { if (dialog) { dialog.remove(); dialog = null; } }

  function open(opts) {
    opts = opts || {};
    forced = !!opts.forced;
    close();
    css();
    dialog = document.createElement('div');
    dialog.className = 'ibo-pw-overlay';
    dialog.id = 'ibo-pw-dialog';
    dialog.setAttribute('role', 'dialog');
    dialog.setAttribute('aria-modal', 'true');
    dialog.setAttribute('aria-labelledby', 'ibo-pw-title');
    dialog.innerHTML = '<form class="ibo-pw-box" id="ibo-pw-form" novalidate autocomplete="off">' +
      '<h2 id="ibo-pw-title">' + (forced ? 'Alteração de senha obrigatória' : 'Alterar minha senha') + '</h2>' +
      '<p>' + (forced ? 'Sua conta está utilizando uma senha provisória. Por segurança, você precisa definir uma nova senha pessoal para acessar as funcionalidades do IBO. O acesso será liberado automaticamente após a alteração.' : 'Informe sua senha atual e escolha uma nova senha com pelo menos 8 caracteres.') + '</p>' +
      (forced ? '' : '<label>Senha atual<input type="password" id="ibo-pw-current" autocomplete="current-password" required></label>') +
      '<label>Nova senha<input type="password" id="ibo-pw-new" autocomplete="new-password" minlength="8" maxlength="72" required></label>' +
      '<label>Confirmar nova senha<input type="password" id="ibo-pw-confirm" autocomplete="new-password" minlength="8" maxlength="72" required></label>' +
      '<div class="ibo-pw-msg" id="ibo-pw-msg" role="status" aria-live="polite"></div>' +
      '<div class="ibo-pw-actions">' + (forced ? '<button type="button" id="ibo-pw-exit">Sair</button>' : '<button type="button" id="ibo-pw-cancel">Cancelar</button>') +
      '<button type="submit" id="ibo-pw-submit">' + (forced ? 'Salvar nova senha' : 'Salvar senha') + '</button></div></form>';
    document.body.appendChild(dialog);
    var form = dialog.querySelector('#ibo-pw-form');
    form.addEventListener('submit', submit);
    var cancel = dialog.querySelector('#ibo-pw-cancel');
    if (cancel) cancel.addEventListener('click', close);
    var exit = dialog.querySelector('#ibo-pw-exit');
    if (exit) exit.addEventListener('click', async function () {
      try { await getClient().auth.signOut(); } catch (e) { /* segue para recarregar */ }
      location.reload();
    });
    (dialog.querySelector('input') || form).focus();
  }

  function msg(text, ok) {
    var el = document.getElementById('ibo-pw-msg');
    if (!el) return;
    el.textContent = text || '';
    el.className = 'ibo-pw-msg' + (ok ? ' ok' : '');
  }

  function friendly(error) {
    var c = String((error && (error.code || error.message)) || '');
    if (/same_password|different from the old/i.test(c)) return 'Escolha uma senha diferente da atual.';
    if (/weak_password|at least|should be/i.test(c)) return 'A senha não atende à política de segurança. Use uma senha mais forte.';
    if (/invalid_credentials|Invalid login/i.test(c)) return 'A senha atual está incorreta.';
    if (/reauth|recent/i.test(c)) return 'Por segurança, saia e entre novamente antes de trocar a senha.';
    return 'Não foi possível alterar a senha. Tente novamente.';
  }

  async function submit(ev) {
    ev.preventDefault();
    var c = getClient();
    var btn = document.getElementById('ibo-pw-submit');
    var nova = document.getElementById('ibo-pw-new').value;
    var conf = document.getElementById('ibo-pw-confirm').value;
    var atualEl = document.getElementById('ibo-pw-current');
    if (!c) { msg('Serviço indisponível. Recarregue a página.'); return; }
    if (nova.length < 8) { msg('A nova senha deve ter pelo menos 8 caracteres.'); return; }
    if (nova !== conf) { msg('A confirmação não confere com a nova senha.'); return; }
    btn.disabled = true; msg('');
    try {
      if (atualEl) {
        var u = await c.auth.getUser();
        var email = u && u.data && u.data.user && u.data.user.email;
        if (!email) throw { code: 'reauth' };
        var chk = await c.auth.signInWithPassword({ email: email, password: atualEl.value });
        if (chk.error) throw chk.error;
      }
      var r = await c.auth.updateUser({ password: nova });
      if (r.error) throw r.error;
      var done = await c.rpc('ibo_complete_password_change');
      if (done && done.error) throw done.error;
      msg('Senha alterada com sucesso.', true);
      setTimeout(function () { if (forced) location.reload(); else close(); }, forced ? 800 : 1200);
    } catch (e) {
      msg(friendly(e));
      btn.disabled = false;
    }
  }

  function addButtons() {
    var targets = [];
    var footer = document.getElementById('menu-rodape');
    if (footer) targets.push(footer);
    var top = document.querySelector('.member-utility') || document.querySelector('.member-header');
    if (top) targets.push(top);
    targets.forEach(function (t) {
      if (t.querySelector('.ibo-pw-link')) return;
      var b = document.createElement('button');
      b.type = 'button'; b.className = 'ibo-pw-link'; b.textContent = 'Alterar minha senha';
      b.addEventListener('click', function () { open({ forced: false }); });
      t.appendChild(b);
    });
  }

  async function checkForced() {
    var c = getClient();
    if (!c) return;
    try {
      var s = await c.auth.getSession();
      if (!s || !s.data || !s.data.session) return;
      var st = await c.rpc('ibo_password_state');
      if (!st || st.error || !st.data) { unavailable(); return; }
      if (st.data.must_change === true) open({ forced: true });
      else close();
    } catch (e) { unavailable(); }
  }

  // Falha fechada: se não for possível confirmar o estado da senha, bloqueia a tela e permite tentar de novo ou sair.
  function unavailable() {
    close();
    css();
    dialog = document.createElement('div');
    dialog.className = 'ibo-pw-overlay';
    dialog.id = 'ibo-pw-dialog';
    dialog.setAttribute('role', 'alertdialog');
    dialog.setAttribute('aria-modal', 'true');
    dialog.setAttribute('aria-labelledby', 'ibo-pw-title');
    dialog.innerHTML = '<div class="ibo-pw-box">' +
      '<h2 id="ibo-pw-title">Verificação indisponível</h2>' +
      '<p>Não foi possível confirmar o estado da sua senha agora. Por segurança, o acesso fica pausado até a verificação funcionar.</p>' +
      '<div class="ibo-pw-actions"><button type="button" id="ibo-pw-exit">Sair</button>' +
      '<button type="button" id="ibo-pw-retry">Tentar novamente</button></div></div>';
    document.body.appendChild(dialog);
    dialog.querySelector('#ibo-pw-retry').addEventListener('click', function () { checkForced(); });
    dialog.querySelector('#ibo-pw-exit').addEventListener('click', async function () {
      try { await getClient().auth.signOut(); } catch (e) { /* segue para recarregar */ }
      location.reload();
    });
    dialog.querySelector('#ibo-pw-retry').focus();
  }

  window.IBOPassword = { open: open, close: close, check: checkForced, addButtons: addButtons };

  function start() {
    css(); addButtons(); checkForced();
    // Telas montadas depois do login (Gestão) recebem o botão e reverificam a troca pendente.
    var obs = new MutationObserver(function () { addButtons(); });
    obs.observe(document.body, { childList: true, subtree: true });
    var c = getClient();
    if (c && c.auth && c.auth.onAuthStateChange) c.auth.onAuthStateChange(function (e) { if (e === 'SIGNED_IN') setTimeout(checkForced, 300); });
  }
  function waitAndStart(tries) {
    if (window.supabase && typeof window.supabase.createClient === 'function') { start(); return; }
    if (tries > 0) setTimeout(function () { waitAndStart(tries - 1); }, 100);
    else { css(); addButtons(); }
  }
  function boot() { waitAndStart(80); }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot); else boot();
})();
