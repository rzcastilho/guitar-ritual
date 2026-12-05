# Premissas e questões em aberto

## 1. Decisões confirmadas na entrevista

Registradas aqui para separar o que foi decidido do que foi assumido.

| Tema | Decisão |
|---|---|
| Público | Iniciantes, autodidatas intermediários, avançados e profissionais. Usuários compartilham planos. |
| Plataforma | Web responsivo. |
| Modelo de negócio | Gratuito. |
| Sucesso | Constância de estudo, evolução de andamento, retenção, crescimento de cadastros. |
| Compartilhamento | Galeria pública. A cópia leva o plano e os exercícios completos. |
| Áudio | Somente links para arquivos externos. Sem envio de arquivos. |
| Planos prontos | Sim, feitos pela equipe. |
| Outros papéis | Nenhum dentro do produto. |
| Escala | Até mil usuários no primeiro ano. |
| Idiomas | Português e inglês. |
| Microfone | Afinador e gravador funcionam na primeira versão. |
| Conteúdo impróprio | Denúncia por qualquer usuário; remoção pela equipe fora do produto. |
| Acesso | Obrigatório, por rede social; inicialmente Google. |
| Produto | Novo e separado, chamado Guitar Ritual. |

## 2. Premissas

Cada premissa foi adotada para completar a especificação e precisa de confirmação.

| ID | Premissa | Onde aparece |
|---|---|---|
| A-1 | A galeria só é visível a quem está conectado. Não há página pública de um plano para visitantes. | FR-1.4 |
| A-2 | Excluir a conta apaga tudo do usuário, inclusive as publicações, e não afeta as cópias feitas por terceiros. | FR-1.11 |
| A-3 | Excluir um exercício remove os blocos que o usam, depois de uma confirmação que informa quantos são. | FR-2.9 |
| A-4 | O histórico de andamento sobrevive à exclusão do exercício. | FR-2.10 |
| A-5 | Nomes de exercício podem se repetir na mesma conta. | FR-3.12 |
| A-6 | Links de áudio diretos para arquivo tocam dentro do produto; os demais abrem em outra aba. | FR-5.6 |
| A-7 | O usuário pode ter vários planos, com um ativo. O design mostra um único plano; a galeria com cópia torna vários planos necessários. | FR-8.1 |
| A-8 | Em dia de descanso, o usuário pode praticar os blocos de outro dia. | FR-9.3 |
| A-9 | O usuário pode silenciar o metrônomo enquanto vídeo ou áudio toca. Não está no design. | FR-9.17 |
| A-10 | Exercício sem desenho de braço mostra um aviso na prática. No protótipo, aparece uma escala de exemplo. | FR-12.3 |
| A-11 | Gravações ficam só no dispositivo. Decorre da decisão de não haver envio de áudio. | FR-13.5 |
| A-12 | Há uma duração máxima por gravação, a definir. | FR-13.6 |
| A-13 | A tela Progresso permite consultar semanas anteriores. O design mostra só a semana atual. | FR-14.10 |
| A-14 | A galeria ordena por data de publicação. | FR-15.8 |
| A-15 | Um plano retirado pela equipe só pode ser republicado depois de alterado. | FR-17.7 |
| A-16 | Uma publicação denunciada continua visível até a equipe decidir. | FR-17.8 |
| A-17 | A semana começa na segunda-feira e "hoje" segue o fuso do usuário. | DR-8 |
| A-18 | O nome de exibição nas publicações é o nome recebido do provedor; o usuário não escolhe outro. | DM-1 |
| A-19 | A publicação é um retrato do plano; não acompanha as edições do autor automaticamente. | FR-15.12 |
| A-20 | A lista de assuntos da galeria é definida pelo produto, não digitada livremente. | FR-15.2 |
| A-21 | A tablatura aceita casas de 0 a 24; o braço mostra casas de 0 a 17, como no design. | FR-6.6, FR-7.13 |
| A-22 | O usuário pode obter uma cópia dos próprios dados. Não está no design; decorre da legislação de proteção de dados. | FR-1.14 |
| A-23 | As personas foram escritas para esta especificação e não vêm de pesquisa. | `01-personas-and-jobs.md` |
| A-24 | Os números dos requisitos não funcionais são propostas, não medições. | `06-non-functional-requirements.md` |
| A-25 | Quem copia um plano não é avisado quando o original muda ou é retirado. | FR-15.14 |

## 3. Questões em aberto

Ordenadas por impacto: as primeiras bloqueiam decisões de projeto.

| ID | Questão | Por que importa |
|---|---|---|
| Q-1 | Como a equipe opera sem telas no produto? Falta definir o canal que recebe as denúncias, a ferramenta para retirar publicações e carregar conteúdo, quem é responsável e o prazo de resposta. | A galeria pública distribui links de terceiros sem análise prévia. Sem operação definida, conteúdo impróprio fica no ar por tempo indeterminado. É o maior risco do escopo. |
| Q-2 | Quais são os textos dos termos de uso e da política de privacidade? | São exigidos antes do primeiro acesso (NFR-8.2) e definem o que pode ser publicado. |
| Q-3 | Quais provedores vêm depois do Google, e como unir contas da mesma pessoa em provedores diferentes? O que acontece com quem perde a conta no provedor? | Afeta o modelo de identidade desde o início. |
| Q-4 | Quais são os limites por usuário: exercícios, planos, trechos por exercício, compassos por tablatura, publicações? | Sem limites, um único usuário pode degradar a galeria e a busca. |
| Q-5 | Qual é a lista de assuntos da galeria? | Define os filtros (FR-15.6). |
| Q-6 | A galeria deve ordenar ou destacar por popularidade (número de cópias)? | Muda a descoberta e cria incentivo para publicar. |
| Q-7 | Quem copiou um plano deve ser avisado de atualizações do original e poder puxá-las? | Hoje a cópia é independente (A-25). |
| Q-8 | As gravações devem, no futuro, acompanhar o usuário entre dispositivos? Qual a duração máxima de cada uma? | Reabre a decisão de não guardar áudio. |
| Q-9 | As formas CAGED devem ser uma região de casas, como no design, ou a digitação exata de cada forma? | A região aproximada pode incluir ou excluir notas que um professor esperaria ver. |
| Q-10 | O produto deve verificar links de áudio e vídeo ao serem informados e periodicamente nas publicações? | Links quebrados degradam a galeria com o tempo. |
| Q-11 | Além da legislação brasileira, quais outras se aplicam, dado que a interface existe em inglês? | Pode exigir consentimentos e prazos diferentes. |
| Q-12 | Qual é a idade mínima de uso? | O produto atrai iniciantes, muitos deles menores de idade; a galeria é pública. |
| Q-13 | Uma publicação deve ser ocultada automaticamente depois de certo número de denúncias? | Reduz o tempo de exposição enquanto a equipe não responde, ao custo de permitir derrubadas por má-fé. |
| Q-14 | Quais são as metas numéricas de M-1 a M-4? | Sem meta, as métricas não orientam decisões. |
| Q-15 | Os números de desempenho, disponibilidade e precisão propostos em NFR-1, NFR-2 e NFR-9 são aceitos? | Viram critérios de aceite. |
| Q-16 | A tela Progresso deve mostrar dias seguidos de estudo? | Apareceu na ferramenta de referência; não está no design atual. |
| Q-17 | Praticar os blocos de outro dia conta como sessão do dia em que foi praticado? Pode haver mais de uma sessão concluída por dia? | Afeta M-1 e os minutos por dia. |
| Q-18 | O conteúdo da equipe terá quantos planos e exercícios no lançamento, e quem os escreve? | É o caminho de entrada do iniciante (J-2). |
| Q-19 | O produto deve ter tema claro, além do escuro do design? | Não foi decidido. |

## 4. Divergências entre o design e esta especificação

O design foi feito antes da entrevista. Os pontos abaixo estão especificados, mas ainda não desenhados, ou estão desenhados de forma diferente.

| ID | Divergência |
|---|---|
| G-1 | O editor de exercício do design ainda tem a área de anexar arquivos de áudio. A especificação aceita só links (FR-5.1). |
| G-2 | Não há telas para a galeria: lista, página da publicação, publicar, copiar, denunciar. |
| G-3 | Não há lista de planos nem troca de plano ativo. O design tem um único plano. |
| G-4 | Não há estado vazio do Plano para o primeiro acesso. |
| G-5 | Afinador e gravador são apenas visuais no design. Faltam os estados de permissão, de escuta, de gravação e de lista de gravações. |
| G-6 | O menu de conta não tem troca de idioma, exportação de dados nem exclusão de conta. |
| G-7 | O menu principal do design não tem o item Galeria. |
| G-8 | A sessão do design é sempre a de sexta-feira; a especificação usa o dia atual. |
| G-9 | No design, os áudios por link só abrem em outra aba; a especificação prevê player incorporado quando possível (FR-5.6). |
| G-10 | O design não mostra o aviso de alterações não salvas, o aviso de exercício em uso ao excluir, nem os estados sem conexão. |
| G-11 | O design existe só em português. |
| G-12 | A pré-visualização do trecho de vídeo no editor (FR-4.7) não está desenhada; a lista mostra um marcador no lugar da miniatura. |
