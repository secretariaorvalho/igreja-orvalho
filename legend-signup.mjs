import {
  mobileMask,
  cepMask
} from './registration-fields.mjs';

const client = window.supabase?.createClient(
  'https://vjctainlubvwtwbonwbu.supabase.co',
  'sb_publishable_qPHYcnc4MNcXDzkrcB39Kg_XhYD-OMr'
);

const formErrors = {
  'Informe a religião':'Selecione sua religião antes de enviar.',
  'Informe qual é a religião':'Informe qual é sua religião.',
  'Informe a igreja, o líder e o telefone do líder':'Confira a igreja, o nome e o telefone do líder (com DDD).',
  'Dados pessoais incompletos':'Confira os dados pessoais e o endereço.',
  'Dados pessoais inválidos':'Confira o tamanho dos campos pessoais.',
  'Período inválido':'Confira as datas do TOP: o término não pode anteceder o início nem estar no futuro.',
  'Datas inválidas':'Confira as datas do TOP e de nascimento.',
  'Acesso negado':'Sua sessão não está autorizada. Entre novamente ou procure a Secretaria.'
};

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
let fromMember = null;

try {
  if (new URLSearchParams(location.search).get('via') === 'cadastro') {
    const saved = JSON.parse(
      sessionStorage.getItem('ibo-member-continuation') || 'null'
    );

    if (saved && saved.expires > Date.now()) fromMember = saved;
  }
} catch {
  fromMember = null;
}

function prefillFromMember() {
  if (!fromMember) return;

  populating = true;

  try {
    const set = (name, value) => {
      const input = request.elements[name];

      if (input && !input.dataset.touched && !input.value && value) {
        input.value = value;
      }
    };

    set('full_name', fromMember.name);
    set('phone', mobileMask(fromMember.phone || ''));
    set('birth_date', fromMember.birth);
  } finally {
    populating = false;
  }
}

if (fromMember?.email && signup.elements.email && !signup.elements.email.value) {
  signup.elements.email.value = fromMember.email;
}

function say(message) {
  status.textContent = message;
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

accountSwitch.onclick = () => {
  if (busy) return;

  loginMode = !loginMode;

  signup.reset();
  login.reset();

  accountForms();
};

// Campos que a pessoa já digitou nunca são sobrescritos por dados
// carregados do servidor.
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

function fill(record) {
  if (!record) return;

  populating = true;

  try {
    for (
      const input of
      request.querySelectorAll('input,select')
    ) {
      if (input.dataset.touched) continue;

      const value = record[input.name] ?? '';

      input.value =
        input.name === 'phone'
          ? mobileMask(value)
          : input.name === 'postal_code'
            ? cepMask(value)
            : value;
    }
  } finally {
    populating = false;
  }

  toggleReligion();
}

function toggleReligion() {
  const r = request.elements.religion?.value || '';
  const other = r === 'Outros';
  const church = r !== '' && r !== 'Ateu';
  const show = (id, on) => {
    const el = document.getElementById(id);
    if (el) el.style.display = on ? '' : 'none';
  };
  show('rel-other', other);
  show('rel-church', church);
  request.elements.religion_other.required = other;
  for (const n of ['church_community', 'leader_name', 'leader_phone']) {
    request.elements[n].required = church;
  }
}

request.addEventListener('change', e => {
  if (e.target?.name === 'religion') toggleReligion();
});

request.addEventListener('input', e => {
  if (e.target?.name === 'leader_phone') {
    e.target.value = mobileMask(e.target.value);
  }
});

request.addEventListener('reset', () => setTimeout(toggleReligion, 0));

async function user() {
  const result = await client.auth.getUser();

  return result.error
    ? null
    : result.data?.user;
}

async function check() {
  const rev = ++revision;

  hideForms();

  say('Verificando seu cadastro...');

  try {
    if (!client) throw Error('client');

    const u = await user();

    if (rev !== revision) return;

    if (!u) {
      owner = null;
      request.reset();

      accountForms();

      say(
        'Crie sua conta ou entre com uma conta existente.'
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

    if (registration.error || !registration.data) {
      throw Error('access');
    }

    if (registration.data.blocked) {
      owner = null;

      say(
        'Seu acesso está indisponível. ' +
        'Procure a Secretaria.'
      );

      return;
    }

    const [
      pending,
      active,
      personal
    ] = await Promise.all([
      client.rpc('ibo_my_legend_profile_request'),
      client.rpc('ibo_my_legend_period'),
      client.rpc('ibo_my_legend_personal')
    ]);

    if (
      rev !== revision ||
      (await user())?.id !== u.id
    ) {
      return;
    }

    if (
      pending.error ||
      active.error ||
      personal.error
    ) {
      throw Error('access');
    }

    const previousOwner = owner;

    owner = u.id;

    if (previousOwner !== owner) {
      request.reset();
    }

    const approved =
      Array.isArray(active.data) &&
      active.data.length > 0;

    fill(
      pending.data ??
      (
        approved
          ? {
              ...active.data[0],
              ...personal.data
            }
          : null
      )
    );

    if (
      !approved &&
      !pending.data &&
      registration.data.journey !== 'legendario'
    ) {
      // Apenas orienta a retomada do cadastro; não concede acesso.
      await client.rpc(
        'ibo_set_registration_journey',
        { p_journey: 'legendario' }
      );
    }

    if (
      rev !== revision ||
      (await user())?.id !== u.id
    ) {
      return;
    }

    request.hidden = false;

    if (!pending.data && !approved) prefillFromMember();

    if (pending.data) {
      say(
        'Seu cadastro foi enviado e aguarda ' +
        'aprovação da Gestão.'
      );
    } else if (approved) {
      say(
        'Seu cadastro já está aprovado. ' +
        'Você pode solicitar uma atualização.'
      );
    } else {
      say(
        'Sua conta está criada. ' +
        'Preencha seus dados para concluir ' +
        'o cadastro de Legendário.'
      );
    }

  } catch {
    if (rev !== revision) return;

    owner = null;

    say(
      'Não foi possível consultar seu cadastro. ' +
      'Atualize a página para tentar novamente.'
    );
  }
}

async function submit(form, fn) {
  if (busy || !client) return;

  busy = true;

  const button =
    form.querySelector('[type=submit]');

  button.disabled = true;

  try {
    await fn(new FormData(form));

  } catch {
    say(
      'Não foi possível concluir. ' +
      'Confira os dados e tente novamente.'
    );

  } finally {
    busy = false;
    button.disabled = false;
  }
}

signup.onsubmit = e => {
  e.preventDefault();

  submit(signup, async d => {
    const email = String(d.get('email')).trim();
    const password = String(d.get('password'));
    const confirmation = String(d.get('confirmation'));

    if (password !== confirmation) {
      say('As senhas não coincidem.');
      return;
    }

    if (password.length < 8) {
      say(
        'A senha deve possuir pelo menos 8 caracteres.'
      );
      return;
    }

    say('Criando sua conta...');

    const result = await client.auth.signUp({
      email,
      password,
      options: {
        data: {
          registration_journey: 'legendario'
        },
        emailRedirectTo: new URL(
          './cadastro-legendario.html',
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

        login.elements.email.value = email;

        accountForms();

        say(
          'Este e-mail já possui uma conta. ' +
          'Entre para continuar seu cadastro.'
        );

        return;
      }

      if (result.error.status >= 500) {
        loginMode = true;
        signup.reset();
        login.elements.email.value = email;
        accountForms();
        say('Não foi possível criar a conta agora. Se já possui cadastro, entre ou recupere sua senha pelo Portal. Caso contrário, tente cadastrar novamente mais tarde.');
        return;
      }
      say(result.error.code === 'over_email_send_rate_limit' || result.error.status === 429 ? 'Muitas tentativas. Aguarde antes de tentar novamente.' : 'Não foi possível criar a conta. Confira o e-mail e a senha ou entre com sua conta existente.');
      return;
    }

    signup.reset();

    if (result.data?.session) {
      await check();

    } else {
      loginMode = true;

      login.elements.email.value = email;

      accountForms();

      say(
        'Entre com seu e-mail e senha ' +
        'para continuar o cadastro.'
      );
    }
  });
};

login.onsubmit = e => {
  e.preventDefault();

  submit(login, async d => {
    say('Entrando na sua conta...');

    const result =
      await client.auth.signInWithPassword({
        email: String(d.get('email')).trim(),
        password: String(d.get('password'))
      });

    if (result.error) {
      say(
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
  });
};

request.onsubmit = e => {
  e.preventDefault();

  submit(request, async d => {
    const u = owner;
    const rev = revision;
    const p = Object.fromEntries(d);

    if (
      !u ||
      (await user())?.id !== u
    ) {
      throw Error('session');
    }

    if (
      !p.top_date ||
      !p.top_end_date ||
      p.top_end_date < p.top_date
    ) {
      say('Informe o período completo do TOP.');
      return;
    }

    const today = new Intl.DateTimeFormat('en-CA',{timeZone:'America/Sao_Paulo',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date()).reduce((a,x)=>(a[x.type]=x.value,a),{});
    const limit = today.year+'-'+today.month+'-'+today.day;
    if(p.top_end_date>limit || p.top_date>limit || (p.birth_date && p.birth_date>p.top_date)){
      say(formErrors['Datas inválidas']);return;
    }
    if(!['Católico','Evangélico','Espírita','Umbandista','Ateu','Outros'].includes(p.religion)){
      say(formErrors['Informe a religião']);return;
    }
    if(p.religion==='Outros' && String(p.religion_other||'').trim().length<2){
      say(formErrors['Informe qual é a religião']);return;
    }
    if(p.religion!=='Ateu' && (!String(p.church_community||'').trim() || !String(p.leader_name||'').trim() || String(p.leader_phone||'').replace(/\D/g,'').length<10)){
      say(formErrors['Informe a igreja, o líder e o telefone do líder']);return;
    }
    say('Enviando seu cadastro...');

    const result = await client.rpc(
      'ibo_save_legend_profile_request',
      { p }
    );

    if ((await user())?.id !== u || rev !== revision) return;
    if (result.error) {
      say(formErrors[result.error.message] || 'Não foi possível salvar a ficha. Seus dados continuam no formulário. Tente novamente ou procure a Secretaria.');
      return;
    }
    if (result.data !== true) throw Error('save');

    if (fromMember) {
      try {
        await client.rpc('ibo_submit_member_link', {
          p_name: fromMember.name,
          p_birth: fromMember.birth,
          p_phone: fromMember.phone
        });
      } catch {}

      try {
        sessionStorage.removeItem('ibo-member-continuation');
      } catch {}

      fromMember = null;
    }

    if (rev === revision) {
      await check();

      say(
        'Cadastro enviado com sucesso. ' +
        'Aguarde a aprovação da Gestão.'
      );
    }
  });
};

client?.auth.onAuthStateChange(event => {
  if (event === 'SIGNED_OUT') {
    revision++;
    owner = null;

    request.reset();
    signup.reset();
    login.reset();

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

window.addEventListener('pageshow', () => {
  if (!busy) check();
});

window.addEventListener('pagehide', () => {
  revision++;

  owner = null;

  request.hidden = true;

  request.reset();
  signup.reset();
  login.reset();
});
