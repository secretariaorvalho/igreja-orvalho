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

## Cadastro e histórico solicitados
Cadastro: Nome Completo, Nº LGND, TOP, Data, Track, Cidade, UF, País. Data de nascimento adicionada para aniversariantes; aproveitar cadastro de membro quando vinculado, evitar duplicidade. Nº LGND deve ser texto para preservar zeros à esquerda. TOPs que servi: múltiplos registros com TOP, Data, Track, Cidade, UF, País; a repetição de Data foi interpretada provisoriamente como uma data única. Não sobrescrever TOP original. Inclusão pelo próprio Legendário, com regras de validação e eventual revisão a definir. País e UF não presumidos; UF adaptável a outros países. Aniversariantes: nome autorizado e dia/mês. Outros módulos anteriores permanecem como propostas, não exigências confirmadas. Persistência e autorização pendentes.

## Layout aprovado
Início com resumo e aniversariantes; perfil e histórico de TOPs em abas independentes, sem expandir a tela inicial; demais módulos em Mais. Laranja como cor principal e preto como base. #FF7900 é escolha provisória de implementação, não código oficial verificado. Manter histórico separado, filtros e consulta de outros meses previstos para integração.

## Referência visual fornecida
Imagem enviada pelo responsável: bandeira preta com silhueta de caminhante e palavra LEGENDARIOS sobre fundo laranja. Amostragem da imagem: RGB 254,70,14 (#FE460E); não equivale a confirmação de manual oficial. Usar a imagem sem redesenhar, no cabeçalho da área pessoal e administrativa, respeitando proporção. Upload do arquivo original ao repositório ainda pendente. Paleta atualizada. Ícone PWA geral continua IBO.
