# Área Legendário — escopo de desenvolvimento
Uma única identidade autenticada. Vínculo Legendário ativo e verificado independente de ser membro da igreja; gestor possui atribuições restritas ao grupo autorizado. Administrador e Administrador Geral têm acesso de gestão conforme hierarquia; não representam perfil pessoal alheio. Sem acesso automático a terceiros.
## Módulos pessoais
- Meu perfil: Meu cadastro e minha jornada. Permissão: legend.profile.
- Agenda: Encontros e compromissos do grupo. Permissão: legend.agenda.read.
- Aniversariantes: Nome e dia/mês autorizados. Permissão: legend.birthdays.read.
- Eventos e inscrições: Participação nos próximos encontros. Permissão: legend.events.enroll.
- Minha equipe: Informações da equipe vinculada. Permissão: legend.team.read.
- Comunicados: Avisos oficiais do grupo. Permissão: legend.news.read.
- Desafios e missões: Atividades e acompanhamento da jornada. Permissão: pendente de definição.
## Gestão
- Cadastro de Legendários: legend.people.manage.
- Agenda: legend.agenda.manage.
- Eventos e inscrições: legend.events.manage.
- Equipes: legend.team.manage.
- Comunicados: legend.news.manage.
- Relatórios: legend.reports.read.
Aniversariantes: somente nome de exibição e dia/mês, conforme autorização. Não expor dados pessoais completos. Desafios e missões exigem definição de regras antes de habilitação. Prévia HTML não contém dados reais nem acesso operacional. Cadastro, adesão, eventos, inscrições, escopo por grupo, RLS e persistência dependem de inspeção do Supabase. Não alterar produção. Testar acesso externo, vínculo cumulativo, isolamento de grupos, revogação e tentativas diretas por API.
