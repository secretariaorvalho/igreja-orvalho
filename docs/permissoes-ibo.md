# Permissões IBO — proposta de homologação

As permissões administrativas continuam no modelo existente (perfis e permissoes_acesso). Não se altera nenhum papel legado. As novas áreas usam concessões independentes e explícitas por UUID de auth.users, sem inferir autorização por e-mail, nome ou papel. Gestor Legendário exige concessão explícita da área legendario para acessar o portal dela; o papel de gestor não concede acesso administrativo da igreja. Administrador geral poderá administrar concessões futuramente, mas não ganha acesso automático às novas áreas nesta migração inicial. Nenhum usuário recebe concessões automaticamente.

## Implantação
1. Inspecionar esquema, grants, políticas e gatilhos reais em ambiente de homologação separado; confirmar compatibilidade.
2. Executar db/001_area_acessos.sql somente em homologação.
3. Criar contas sintéticas e conceder permissões por operador privilegiado. Nunca usar dados reais para teste.
4. Executar a matriz abaixo via API com JWTs de teste; validar também o sistema legado.
5. Implementar políticas específicas de cada tabela de conteúdo antes de liberar qualquer dado ou operação. O acesso ao portal não substitui RLS.
6. Homologar revogação, expiração de sessão e recuperação de senha. Só depois planejar aplicação em produção com backup e aprovação.

## Matriz de aceitação (não executada)
| Cenário | Resultado esperado |
|---|---|
| Anônimo consulta ibo_area_acessos | Negado |
| Usuário A consulta concessões | Somente linhas de A |
| A filtra pelo UUID de B | Zero linhas |
| A tenta inserir, editar ou apagar concessão | Negado |
| A tem apenas membro | Não tem acesso Legendário |
| A tem apenas legendario | Não tem acesso Membro nem ganha administração |
| A possui ambas as concessões | Ambas reconhecidas |
| A possui gestor_legendario sem legendario | Não abre área Legendário |
| Usuário sem concessões | Nenhuma nova área |
| Revogação durante sessão | Nova consulta não retorna concessão |
| Admin/secretaria/jornada/lider legados | Permissões anteriores inalteradas |
| Erro de consulta ou rede | Nenhuma nova área liberada |

## Reversão
Antes de existir conteúdo dependente, desabilitar o portal novo e remover apenas a tabela nova em uma migração de reversão revisada. Não usar CASCADE nem tocar nas tabelas legadas. Depois de haver concessões reais, preservar/exportar dados antes de qualquer reversão.

Estado: proposta de código, não aplicada nem validada no PostgreSQL.
