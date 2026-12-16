// Edge Function "admin-reset-password": redefine a senha de outra pessoa com senha provisória.
// Fluxo: autoriza (como o próprio usuário) -> prepara (marca troca obrigatória) -> troca a senha -> conclui (encerra sessões e audita).
// Quem pode redefinir é decidido no banco por ibo_next.can_reset_password; esta função não decide permissões.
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

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ erro: 'Método não permitido.' }, 405);

  const url = Deno.env.get('SUPABASE_URL')!;
  const authHeader = req.headers.get('Authorization') || '';
  const token = authHeader.replace(/^Bearer\s+/i, '');
  if (!token) return json({ erro: 'Não autenticado.' }, 401);

  // Cliente com privilégio de serviço (só no servidor) e cliente com a sessão de quem chamou.
  const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const chamador = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { autoRefreshToken: false, persistSession: false },
  });

  // 1) Quem está chamando?
  const { data: auth, error: erroAuth } = await admin.auth.getUser(token);
  if (erroAuth || !auth?.user) return json({ erro: 'Sessão inválida. Entre novamente.' }, 401);
  const ator = auth.user.id;

  // 2) Valida os dados
  let corpo: { target_user_id?: string; temporary_password?: string; confirmation?: string };
  try { corpo = await req.json(); } catch { return json({ erro: 'Dados inválidos.' }, 400); }

  const alvo = String(corpo.target_user_id || '');
  const senha = String(corpo.temporary_password || '');
  const confirmacao = String(corpo.confirmation || '');
  if (!UUID.test(alvo)) return json({ erro: 'Usuário inválido.' }, 400);
  if (alvo === ator) return json({ erro: 'Use "Alterar minha senha" para trocar a sua própria senha.' }, 403);
  if (senha.length < 8 || senha.length > 72) {
    return json({ erro: 'A senha temporária deve ter entre 8 e 72 caracteres.' }, 400);
  }
  if (senha !== confirmacao) return json({ erro: 'A confirmação não confere com a senha.' }, 400);

  // 3) O banco confirma se esta pessoa pode redefinir a senha do alvo (usa a sessão de quem chamou).
  const { error: erroAutoriza } = await chamador.rpc('ibo_authorize_password_reset', { p_target: alvo });
  if (erroAutoriza) return json({ erro: 'Você não tem permissão para redefinir a senha desta pessoa.' }, 403);

  // 4) Marca a troca obrigatória antes de mexer na senha.
  const { error: erroPrepara } = await admin.rpc('ibo_prepare_password_reset', { p_actor: ator, p_target: alvo });
  if (erroPrepara) return json({ erro: 'Não foi possível preparar a redefinição.' }, 500);

  // 5) Troca a senha. Se falhar, desfaz a marcação.
  const { error: erroSenha } = await admin.auth.admin.updateUserById(alvo, { password: senha });
  if (erroSenha) {
    await admin.rpc('ibo_cancel_password_reset', { p_target: alvo });
    const msg = (erroSenha.message || '').toLowerCase();
    if (msg.includes('weak') || msg.includes('password')) {
      return json({ erro: 'Senha recusada. Escolha uma senha mais forte.' }, 400);
    }
    return json({ erro: 'Não foi possível redefinir a senha.' }, 500);
  }

  // 6) Conclui: guarda o hash, encerra as sessões da pessoa e registra auditoria.
  const { error: erroConclui } = await admin.rpc('ibo_finish_password_reset', { p_actor: ator, p_target: alvo });
  if (erroConclui) {
    return json({ erro: 'A senha foi alterada, mas a conclusão falhou. Tente redefinir novamente.' }, 500);
  }

  return json({ ok: true });
});
