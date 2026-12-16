// Edge Function "criar-usuario": só administradores logados podem criar contas.
import { createClient } from 'npm:@supabase/supabase-js@2';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const json = (corpo: unknown, status = 200) =>
  new Response(JSON.stringify(corpo), {
    status,
    headers: { ...CORS, 'Content-Type': 'application/json' },
  });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ erro: 'Método não permitido.' }, 405);

  const admin = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { autoRefreshToken: false, persistSession: false } },
  );

  // 1) Quem está chamando? (valida o login pelo token)
  const token = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '');
  if (!token) return json({ erro: 'Não autenticado.' }, 401);
  const { data: auth, error: erroAuth } = await admin.auth.getUser(token);
  if (erroAuth || !auth?.user) return json({ erro: 'Sessão inválida. Entre novamente.' }, 401);

  // 1b) Nível de acesso real (novo modelo): exige sessão ativa, conta não bloqueada e sem troca de senha pendente.
  // ibo_my_access_tier() usa a sessão de quem chamou e devolve nulo quando algum desses controles falha.
  const chamador = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const { data: nivel, error: erroNivel } = await chamador.rpc('ibo_my_access_tier');
  if (erroNivel || !['general', 'admin'].includes(String(nivel || ''))) {
    return json({ erro: 'Seu acesso não permite criar usuários.' }, 403);
  }

  // 2) É administrador?
  const { data: perfil, error: erroLeitura } = await admin
    .from('perfis').select('papel').eq('user_id', auth.user.id).maybeSingle();
  if (erroLeitura) {
    return json({ erro: 'Falha ao verificar permissão: ' + erroLeitura.message }, 500);
  }
  if (!perfil) {
    return json({ erro: 'Perfil não encontrado para o usuário logado.' }, 403);
  }
  if (perfil.papel !== 'admin') {
    return json({ erro: 'Apenas administradores podem criar usuários (seu acesso: ' + perfil.papel + ').' }, 403);
  }

  // 3) Valida os dados
  let corpo: { nome?: string; email?: string; senha?: string; papel?: string; celula_id?: number | null };
  try { corpo = await req.json(); } catch { return json({ erro: 'Dados inválidos.' }, 400); }

  const nome = String(corpo.nome || '').trim();
  const email = String(corpo.email || '').trim().toLowerCase();
  const senha = String(corpo.senha || '');
  const papel = String(corpo.papel || '');
  const celulaId = corpo.celula_id == null || corpo.celula_id === ('' as unknown) ? null : Number(corpo.celula_id);

  if (nome.length < 2 || nome.length > 120) {
    return json({ erro: 'Informe o nome (de 2 a 120 caracteres).' }, 400);
  }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 200) {
    return json({ erro: 'E-mail inválido.' }, 400);
  }
  if (senha.length < 8 || senha.length > 72) {
    return json({ erro: 'A senha provisória deve ter entre 8 e 72 caracteres.' }, 400);
  }
  if (papel === 'admin' || papel === 'general') return json({ erro: 'Nomeação de administrador exige aprovação do Administrador Geral.' }, 403);
  if (!['secretaria', 'jornada', 'lider'].includes(papel)) {
    return json({ erro: 'Acesso inválido.' }, 400);
  }
  if (papel === 'lider' && (celulaId === null || !Number.isInteger(celulaId) || celulaId <= 0)) {
    return json({ erro: 'Escolha a célula do líder.' }, 400);
  }

  // 4) Cria a conta (já confirmada) e define o acesso
  const { data: criado, error: erroCriar } = await admin.auth.admin.createUser({
    email, password: senha, email_confirm: true,
  });
  if (erroCriar || !criado?.user) {
    const msg = (erroCriar?.message || '').toLowerCase();
    if (msg.includes('already') || msg.includes('registered')) {
      return json({ erro: 'Já existe um usuário com este e-mail.' }, 409);
    }
    return json({ erro: 'Não foi possível criar o usuário.' }, 400);
  }

  const { error: erroPerfil } = await admin
    .from('perfis')
    .upsert({ user_id: criado.user.id, email, papel, nome, celula_id: papel === 'lider' ? celulaId : null }, { onConflict: 'user_id' });
  if (erroPerfil) {
    return json({ erro: 'Usuário criado, mas não foi possível definir o acesso. Ajuste na lista.' }, 500);
  }

  return json({ ok: true });
});