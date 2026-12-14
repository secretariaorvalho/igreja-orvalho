# IBO — regras de acesso aprovadas (versão inicial, evolutiva)

## Regras de negócio
- Uma identidade autenticada por pessoa, com vínculos cumulativos.
- Todo membro ativo e aprovado tem direito à área Membro após ativação da conta e vinculação segura ao cadastro existente. Não exigir concessão manual adicional.
- Cadastro público permanece aguardando aprovação. A aprovação permite convite de ativação; a conta só é vinculada após verificação de identidade. Não associar automaticamente pelo nome ou e-mail informado no formulário. E-mail de autenticação deve ser verificado; prever fluxo assistido para quem não possui e-mail.
- Legendários inicialmente membros da igreja; permitir também externos em integração. A associação Legendário é independente e aprovada por responsável. Ao tornar-se membro, preservar a mesma conta.
- Gestor Legendário administra seu grupo, agendas, comunicados e inscrições, sem ganhar privilégios administrativos da igreja. Administrador geral tem acesso de gestão às três áreas.
- Administrador geral não recebe um cadastro pessoal fictício: telas de perfil pessoal exibem somente o vínculo real da própria pessoa, se houver.
- Secretaria, Jornada e líderes preservam integralmente as permissões legadas; não ganham privilégios Legendário automaticamente.
- Visitantes e solicitantes pendentes não recebem acesso operacional automaticamente.
- Membro vê somente seu próprio cadastro, agenda da igreja, célula, ministérios e demais conteúdos autorizados.
- Legendário vê seu próprio perfil, agenda, aniversariantes, comunicados, encontros e conteúdo do grupo. Não ganha acesso a cadastros completos de terceiros.
- Aniversariantes: nome de exibição e dia/mês, conforme autorização e preferências; não expor ano, endereço ou contatos.
- Administração e concessões verificadas no banco, não apenas pela interface.

## Implementação e segurança
Inspecionar schema real, tipos de IDs, RLS, grants, gatilhos, funções de aprovação e criação de usuário antes de redigir migração executável. Modelar vínculo verificado entre auth.users e cadastro existente, associação Legendário independente e gestão do grupo. Permissão Membro derivada do estado ativo e não excluído do cadastro vinculado; Legendário derivada da associação ativa; administrador geral derivado de papel admin legado verificado no servidor. Bloqueios de sessão e revogação devem valer também em consultas diretas. Não modificar políticas legadas sem revisão e testes de regressão. Não disponibilizar tabelas pessoais em consultas amplas. Usar dados sintéticos em homologação.

## Critérios de aceitação (pendentes)
1. Anônimo ou cadastro aguardando aprovação não acessa módulos protegidos.
2. Membro aprovado com conta vinculada vê seus dados sem concessão adicional.
3. Aprovação sem vínculo verificado não permite reivindicar cadastro de terceiro.
4. Membro inativado ou excluído perde acesso de membro.
5. Legendário externo autorizado acessa somente o grupo.
6. Legendário externo aprovado como membro mantém a mesma identidade e acumula acesso.
7. Gestor Legendário gerencia o grupo, mas não a administração geral.
8. Administrador geral gerencia as três áreas; perfil pessoal não representa terceiros.
9. Secretaria, Jornada e líderes mantêm limites legados.
10. Usuário não consegue ler dados pessoais de outro por URL, API ou UUID.
11. Usuário não consegue elevar suas próprias permissões.
12. Revogação impede consultas subsequentes; erro de rede não libera áreas.
13. Aniversários respeitam autorização e minimização dos dados.
14. Convite expirado ou reutilizado não ativa outra conta.
15. Recuperação de senha e login compartilhado funcionam no novo domínio.
16. Cadastro público e aprovação existentes continuam funcionando.

## Implantação
A proposta SQL anterior foi retirada por não representar estas regras. Não executar db/001_area_acessos.sql. Preparar nova migração após inspeção do Supabase; homologar isoladamente com backup, regressão e plano de reversão antes da aplicação em produção. Nenhuma alteração no banco foi realizada.

## Revisão aprovada: padrões e exceções individuais
Sete padrões iniciais: Administrador, Secretaria, Jornada, Líder, Membro, Legendário e Gestor de Legendários. Padrões acumuláveis e novos padrões personalizáveis. Membro e Legendário exigem vínculo verificado; o padrão pessoal não substitui a aprovação. As permissões efetivas legadas serão importadas do banco, não sobrescritas pelos valores iniciais documentados. Exceção individual: Padrão (herdar união dos padrões), Permitir (delegar ação específica), Bloquear (negar ação específica). Bloqueio da conta e requisitos de vínculo prevalecem; administrador geral verificado é reservado, não clonável nem delegável por exceção. A permissão access.manage é exclusiva do administrador geral. O último administrador não poderá ser removido ou bloqueado sem mecanismo seguro de recuperação. Permissões por ação não ampliam automaticamente o escopo de dados (por exemplo, líder continua restrito à própria célula). Gestão de Rede de Oração é delegável sem liberar as demais rotinas administrativas. Mudanças devem ser auditadas no servidor, sem autoelevação. Criar, editar e duplicar padrões comuns será permitido ao administrador, sem duplicar privilégios reservados.
O modelo access-model.mjs e os testes são referência de protótipo; não constituem autorização real nem substituem RLS. Ainda não integrados à interface ou ao banco. A precedência e os limites serão validados em homologação.

## Revisão posterior — oito padrões e hierarquia administrativa
Esta seção substitui a regra anterior de exclusividade de access.manage e a associação automática do papel legado admin ao Administrador Geral. Administrador Geral e Administrador são níveis reservados distintos; ambos gerenciam acessos comuns, somente Geral gerencia contas administrativas. Administrador não altera, bloqueia, exclui, revoga ou promove contas privilegiadas, nem a si mesmo; padrões personalizados e exceções não delegam access.manage ou access.privileged. Nenhuma mutação pode contornar a proteção via alteração de identidade, perfil, vínculo, convite, recuperação ou exclusão. Proteger o último Geral ativo com verificação transacional e bloqueio concorrente no servidor. A conta inicial Geral será definida após verificar titularidade; preservar os demais acessos legados. Não executar migração antes de inspecionar o banco. Os dados do ator, alvo e contagem devem ser obtidos no servidor; a função JS é somente referência de homologação. Auditar cada alteração e impedir autoelevação.

## Solicitações de nomeação e revogação administrativa
Administrador ativo pode solicitar nomeação de outro usuário comum como Administrador ou revogação de outro Administrador, com justificativa. Não pode solicitar promoção de si mesmo nem alteração de Administrador Geral. Solicitação pendente não altera privilégios. Somente Administrador Geral ativo pode aprovar ou recusar; validar novamente ator, alvo, nível atual, estado da conta e ausência de conflito na decisão. Impedir aprovação da própria solicitação quando houver fluxo de solicitação; ação direta do Geral continua sujeita às proteções existentes. Aplicar aprovação e alteração de acesso atomicamente, com proteção contra repetição e concorrência. Registrar solicitante, alvo, ação, justificativa, datas, decisão e decisor na auditoria. Administrador consulta suas solicitações; Geral consulta todas. Notificação interna ao Geral e retorno ao solicitante previstos. Implementação no banco e interface pendente; nenhuma alteração de acesso real.
