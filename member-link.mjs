
import {
  attachMobile,
  mobileMask
} from './registration-fields.mjs';

const client = window.supabase?.createClient(
  'https://vjctainlubvwtwbonwbu.supabase.co',
  'sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr'
);

const el = id => document.getElementById(id);

const status = el('status');
const signup = el('signup');
const login = el('login');
const request = el('request');
const accountSwitch = el('account-switch');

let owner = null;
let revision = 0;
let busy = false;
let loginMode = false;
let populating = false;
let continuation = null;

try {
  const saved = JSON.parse(
    sessionStorage.getItem(
      'ibo-member-continuation'
    ) || 'null'
  );

  if (saved && saved.expires > Date.now()) {
    continuation = saved;
  } else {
    sessionStorage.removeItem(
      'ibo-member-continuation'
    );
  }
} catch {
  continuation = null;
}

function show(message) {
  status.textContent = message;
  el('link-pending').hidden = true;
  status.hidden = false;
  el('link-intro').hidden = false;
  el('portal-return').textContent = 'Entrar / voltar ao portal';
}

function hideForms() {
  signup.hidden = true;
  login.hidden = true;
  request.hidden = true;
  accountSwitch.hidden = true;
}

function accountForms() {
  request.hidden = true;
  signup.hidden = loginMode;
  login.hidden = !loginMode;
  accountSwitch.hidden = false;

  accountSwitch.textContent = loginMode
    ? 'Ainda não tenho conta. Cadastrar'
    : 'Já tenho conta. Entrar';
}

accountSwitch.addEventListener('click', () => {
  if (busy) return;

  loginMode = !loginMode;

  signup.reset();
  login.reset();

  accountForms();
});

// Campos que a pessoa já digitou nunca são sobrescritos.
request.addEventListener('input', e => {
  if (!populating && e.target?.name) {
    e.target.dataset.touched = '1';
  }
});

request.addEventListener('reset', () => {
  for (const input of request.elements) {
    delete input.dataset.touched;
  }
});

function prefill(form, keys) {
  if (!continuation) return;

  populating = true;

  try {
    for (const key of keys) {
      const input = form.elements.namedItem(key);

      if (
        input &&
        !input.value &&
        !input.dataset.touched &&
        typeof continuation[key] === 'string'
      ) {
        input.value = key === 'phone'
          ? mobileMask(continuation[key])
          : continuation[key];
      }
    }
  } finally {
    populating = false;
  }
}

function finishContinuation() {
  continuation = null;

  try {
    sessionStorage.removeItem(
      'ibo-member-continuation'
    );
  } catch {}
}

async function user() {
  const result = await client.auth.getUser();

  return result.error
    ? null
    : result.data?.user;
}

async function check() {
  const rev = ++revision;

  hideForms();

  show('Verificando seu cadastro...');

  try {
    if (!client) throw Error('client');

    const u = await user();

    if (rev !== revision) return;

    if (!u) {
      owner = null;

      request.reset();

      accountForms();

      prefill(signup, ['email']);

      show(
        'Crie sua conta ou entre com uma ' +
        'conta existente.'
      );

      return;
    }

    // Garante a conta de acesso e informa a situação cadastral.
    const registration =
      await client.rpc('ibo_registration_state');

    if (
      rev !== revision ||
      (await user())?.id !== u.id
    ) {
      return;
    }

    if (
      registration.error ||
      !registration.data
    ) {
      throw Error('access');
    }

    const state = registration.data;

    if (state.blocked) {
      owner = null;

      show(
        'Seu acesso está indisponível. ' +
        'Procure a Secretaria.'
      );

      return;
    }

    if (owner !== u.id) {
      request.reset();
    }

    owner = u.id;

    if (state.member_linked) {
      finishContinuation();

      show(
        'Seu cadastro já está aprovado. ' +
        'Acesse sua área de membro pelo portal.'
      );

      return;
    }

    if (state.member_pending) {
      finishContinuation();

      show('');
      status.hidden = true;
      el('link-intro').hidden = true;
      el('link-pending').hidden = false;
      el('portal-return').textContent = 'Voltar ao Portal';

      return;
    }

    if (state.journey !== 'membro') {
      // Apenas orienta a retomada do cadastro; não concede acesso.
      await client.rpc(
        'ibo_set_registration_journey',
        { p_journey: 'membro' }
      );
    }

    if (
      rev !== revision ||
      (await user())?.id !== u.id
    ) {
      return;
    }

    request.hidden = false;

    prefill(request, [
      'name',
      'birth',
      'phone'
    ]);

    let rejection = null;

    try {
      const rr = await client.rpc('ibo_my_rejection');
      rejection = rr.error ? null : rr.data;
    } catch {
      rejection = null;
    }

    if (rev !== revision) return;

    show(
      rejection?.kind === 'member_link' && rejection.reason
        ? 'Seu cadastro não foi aprovado. Motivo: ' +
          String(rejection.reason) +
          '. Corrija os dados e envie novamente.'
        : 'Sua conta está criada. ' +
          'Preencha seus dados para concluir ' +
          'a solicitação de cadastro.'
    );

  } catch {
    if (rev !== revision) return;

    owner = null;

    show(
      'Não foi possível consultar seu cadastro. ' +
      'Atualize a página e tente novamente.'
    );
  }
}

signup.addEventListener(
  'submit',
  async e => {
    e.preventDefault();

    if (busy || !client) return;

    const d = new FormData(signup);

    const email =
      String(d.get('email')).trim();

    const password =
      String(d.get('password'));

    const confirmation =
      String(d.get('confirmation'));

    if (password !== confirmation) {
      show('As senhas não coincidem.');
      return;
    }

    if (password.length < 8) {
      show(
        'A senha deve possuir pelo menos ' +
        '8 caracteres.'
      );
      return;
    }

    busy = true;

    const button =
      signup.querySelector('[type=submit]');

    button.disabled = true;

    show('Criando sua conta...');

    try {
      const result = await client.auth.signUp({
        email,
        password,
        options: {
          data: {
            registration_journey: 'membro'
          },
          emailRedirectTo: new URL(
            './solicitar-acesso.html',
            location.href
          ).href
        }
      });

      if (result.error) {
        if (
          result.error.code === 'user_already_exists'
        ) {
          loginMode = true;

          signup.reset();

          login.elements.login_email.value = email;

          accountForms();

          show(
            'Este e-mail já possui uma conta. ' +
            'Entre para continuar seu cadastro.'
          );

          return;
        }

        throw result.error;
      }

      signup.reset();

      if (result.data?.session) {
        await check();

      } else {
        loginMode = true;

        login.elements.login_email.value = email;

        accountForms();

        show(
          'Entre com seu e-mail e senha ' +
          'para continuar o cadastro.'
        );
      }

    } catch {
      show(
        'Não foi possível concluir a criação ' +
        'da conta. Confira os dados e tente novamente.'
      );

    } finally {
      busy = false;
      button.disabled = false;
    }
  }
);

login.addEventListener(
  'submit',
  async e => {
    e.preventDefault();

    if (busy || !client) return;

    const d = new FormData(login);

    busy = true;

    const button =
      login.querySelector('[type=submit]');

    button.disabled = true;

    show('Entrando na sua conta...');

    try {
      const result =
        await client.auth.signInWithPassword({
          email: String(d.get('login_email')).trim(),
          password: String(d.get('login_password'))
        });

      if (result.error) {
        show(
          result.error.code === 'email_not_confirmed'
            ? 'Seu e-mail ainda não foi confirmado. ' +
              'Procure a Secretaria.'
            : 'E-mail ou senha incorretos. ' +
              'Confira os dados e tente novamente.'
        );

        return;
      }

      login.reset();

      await check();

    } catch {
      show(
        'Não foi possível entrar. ' +
        'Tente novamente.'
      );

    } finally {
      busy = false;
      button.disabled = false;
    }
  }
);

request.addEventListener(
  'submit',
  async e => {
    e.preventDefault();

    if (
      busy ||
      !owner ||
      !client
    ) {
      return;
    }

    const rev = revision;
    const u = owner;
    const d = new FormData(request);

    const name =
      String(d.get('name') || '').trim();

    const birth = d.get('birth');

    const phone =
      String(d.get('phone') || '')
        .replace(/\D/g, '');

    if (
      !name ||
      !birth ||
      phone.length < 10 ||
      phone.length > 11
    ) {
      show(
        'Confira seu nome, data de nascimento ' +
        'e telefone antes de enviar.'
      );
      return;
    }

    busy = true;

    const button =
      request.querySelector('[type=submit]');

    button.disabled = true;

    show('Enviando sua solicitação de vinculação...');

    try {
      if ((await user())?.id !== u) {
        throw Error('session');
      }

      const result = await client.rpc(
        'ibo_submit_member_link',
        {
          p_name: name,
          p_birth: birth,
          p_phone: phone
        }
      );

      if (
        result.error ||
        result.data !== true ||
        (await user())?.id !== u
      ) {
        throw Error('save');
      }

      if (rev !== revision) return;

      finishContinuation();

      request.reset();

      await check();

    } catch {
      if (rev === revision) {
        show(
          'Não foi possível enviar sua solicitação de vinculação. ' +
          'Confira os dados e tente novamente.'
        );
      }

    } finally {
      busy = false;
      button.disabled = false;
    }
  }
);

client?.auth.onAuthStateChange(event => {
  if (event === 'SIGNED_OUT') {
    revision++;

    owner = null;

    signup.reset();
    login.reset();
    request.reset();

    setTimeout(check, 0);

    return;
  }

  if (
    event === 'SIGNED_IN' &&
    !busy &&
    !owner
  ) {
    setTimeout(() => {
      if (!busy && !owner) {
        check();
      }
    }, 0);
  }
});

window.addEventListener(
  'pageshow',
  () => {
    if (!busy) check();
  }
);

window.addEventListener(
  'pagehide',
  () => {
    revision++;

    owner = null;

    signup.reset();
    login.reset();
    request.reset();

    request.hidden = true;
  }
);
