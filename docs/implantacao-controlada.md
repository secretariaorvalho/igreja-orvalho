# IBO: roteiro de implantação controlada
Status: candidato, não autorizado para ativação. CI PostgreSQL sintético não substitui teste de REST e navegador.
1. Backup verificável de dados, funções, ACL, políticas e versão da Edge existente. Não colocar dump de dados pessoais no GitHub.
2. Confirmar titularidade do primeiro general e papel anterior dos outros administradores; não inferir pelo nome ou e-mail. Mapear cada perfil antigo. Confirmar que há pelo menos um general ativo.
3. Implantar primeiro apenas estruturas privadas e funções sem grants; comparar inventário, testar que legado continua funcionando. Não executar fixture nem arquivos design-legacy-* nessa fase.
4. Em janela de manutenção, revisar e aplicar guard, sync, permission-hardening e substituição da Edge criar-usuario como conjunto; não habilitar painel isoladamente. Confirmar revogação e restauração do papel anterior, provisionamento e bloqueio. Verificar prevenção de bypass via legacy APIs, service_role e auth.
5. Conceder somente funções explicitamente aprovadas; nunca acesso direto às tabelas ibo_next. Validar schemas expostos. Testar REST anon, membro, legendário, gestor, admin e general. Verificar sessão revogada.
6. Publicar assets estáticos no Cloudflare Pages em conta da igreja, sem segredos, sem SQL, testes ou documentação interna. Usar HTTPS e origem/redirects autorizados no Supabase. Manter GitHub Pages antigo até aceite.
7. Testar login, recuperação, cadastro, oração, aniversários, TOPs, conteúdo, inscrições e administração com contas de homologação. Testar instalação Android e iOS, logout e ausência de cache privado.
8. Só após aceite, liberar tráfego e retirar legado quando seguro.
Rollback: desabilitar UI e RPC novas, preservar evidências e dados; restaurar Edge e definições ACL/políticas/funções da versão pré-corte em ordem inversa, com plano de reconciliação de papéis e dados; nunca simplesmente remover tabela com dados novos. Testar login antigo. Não executar rollback destrutivo automático.
