# Publicação IBO — Cloudflare Pages

Usar exclusivamente a conta da Igreja Batista Orvalho. Não alterar o GitHub Pages existente, DNS ou domínio durante a homologação.

## Integração Git

- Repositório: secretariaorvalho/igreja-orvalho
- Branch: pwa-cloudflare-staging (somente homologação até aprovação)
- Framework preset: None
- Build command: `node scripts/build-pages.mjs`
- Build output directory: `dist`
- Root directory: raiz do repositório
- NODE_VERSION: 22
- Não inserir chaves privadas do Supabase no ambiente de build.

Usar o endereço pages.dev atribuído pelo Cloudflare. Não configurar domínio personalizado nesta etapa.

## Validação após deploy

1. Conferir portal.html, manifest.webmanifest, sw.js e ícones PNG 192/512/180 via HTTPS.
2. Confirmar que arquivos SQL, testes, previews e documentação não são publicados.
3. Confirmar login, saída e bloqueio de consultas sem sessão. Usar contas autorizadas; não realizar nomeações/revogações reais como teste.
4. Conferir redirecionamentos de recuperação de senha antes de habilitá-los no novo domínio; preservar URLs legadas.
5. Android: Chrome, instalar aplicativo; iPhone: Safari, Compartilhar, Adicionar à Tela de Início.
6. Não substituir o endereço oficial até aprovação dos testes. Para rollback, manter o endereço antigo e suspender a divulgação do novo.
