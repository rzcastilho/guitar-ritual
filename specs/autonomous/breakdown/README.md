# Guitar Ritual — Wave Breakdown

## Summary

O Guitar Ritual é um produto web responsivo, gratuito, em português e inglês, com entrada obrigatória pela conta Google. O guitarrista monta uma biblioteca de exercícios (instruções, trechos de vídeo do YouTube, links de áudio, tablatura e desenho no braço), distribui esses exercícios em um plano semanal por blocos, pratica a sessão do dia com cronômetro, metrônomo e material na mesma tela, registra o andamento limpo e acompanha a evolução. Uma galeria pública permite copiar planos prontos da equipe e publicar e copiar planos de outros usuários, com denúncia tratada pela equipe fora do produto.

## Source documents

| Document | Waves | Covers |
|---|---|---|
| [guitar-ritual/](../guitar-ritual/00-overview.md) (macroespecificação em 11 arquivos, `00-overview.md` a `10-glossary.md`) | 001–007 | Produto inteiro, primeira versão. Fonte: design de sete telas + entrevista de 4 de dezembro de 2026. |

## Wave sequence

### 001 — MVP

O ciclo central de ponta a ponta: entrar com Google, criar exercícios com trechos de vídeo, montar a semana em blocos, praticar o dia com cronômetro, player de trechos e metrônomo, e registrar o andamento limpo para recomeçar dali. Os exercícios modelo da equipe garantem que ninguém começa com a biblioteca vazia. É o menor produto que entrega os trabalhos de prioridade A ligados à prática (saber o que estudar hoje, material pronto na tela, registrar andamento, planejar a semana, guardar o trecho exato do vídeo). Fica de fora tudo que não é necessário para esse ciclo: tablatura, braço, áudios, tela de Progresso, galeria, inglês e microfone. Tem 9 arquivos, acima dos 3–8 usuais, porque o ciclo plano → prática → andamento só fica completo com todos eles.

1. [001 — Esqueleto navegável](001-mvp/001-esqueleto.md) — produto no ar com tela de entrada, menu, base de segurança, acessibilidade e catálogo de textos.
2. [002 — Entrada com Google](001-mvp/002-entrada-com-google.md) — conta criada no primeiro acesso, área restrita, menu de conta e sair.
3. [003 — Biblioteca de exercícios](001-mvp/003-biblioteca-de-exercicios.md) — listar, buscar, filtrar, criar, editar e excluir exercícios.
4. [004 — Trechos de vídeo no exercício](001-mvp/004-trechos-de-video.md) — guardar intervalos exatos de vídeos do YouTube.
5. [005 — Plano semanal em blocos](001-mvp/005-plano-semanal.md) — montar a semana com blocos ajustáveis e gravação automática.
6. [006 — Sessão de prática do dia](001-mvp/006-sessao-do-dia.md) — blocos do dia, cronômetro preciso, conclusão, resumo e retomada.
7. [007 — Player de trechos de vídeo](001-mvp/007-player-de-trechos.md) — reproduzir o trecho com repetição e velocidade na sessão e no editor.
8. [008 — Metrônomo e andamento limpo](001-mvp/008-metronomo-e-andamento-limpo.md) — metrônomo preciso que começa no último andamento limpo registrado.
9. [009 — Exercícios modelo da equipe](001-mvp/009-exercicios-modelo.md) — modelos visíveis a todos, personalizáveis, carregados pela equipe por fora.

### 002 — Planos prontos

O caminho de entrada da iniciante: escolher um plano pronto da equipe e praticar no mesmo dia. Vem logo depois do MVP porque "começar por um plano pronto" (JTBD-5) é prioridade A e é o que segura quem não sabe montar rotina. Exige vários planos por usuário, uma galeria só de leitura com os planos da equipe e a cópia completa. A publicação por usuários fica para a onda 006, então esta onda vai ao ar sem conteúdo de terceiros para moderar.

1. [001 — Vários planos e plano ativo](002-planos-prontos/001-varios-planos.md) — criar, duplicar, excluir planos e trocar o ativo.
2. [002 — Galeria de planos prontos](002-planos-prontos/002-galeria-de-planos-prontos.md) — buscar, filtrar e ver planos da equipe em modo de leitura.
3. [003 — Copiar plano para minha conta](002-planos-prontos/003-copiar-plano.md) — cópia tudo ou nada, independente, com escolha de plano ativo.

### 003 — Material do exercício

Completa o exercício para o autodidata intermediário e o avançado: tablatura, braço configurável (escalas, acordes, graus, regiões, desenho manual) e áudios de apoio por link, todos visíveis na sessão. Vem depois dos planos prontos porque os exercícios já são úteis só com instruções e vídeo, e porque é a onda mais pesada; cada arquivo, ao entrar, passa a ser incluído nas cópias de planos já existentes.

1. [001 — Tablatura](003-material-do-exercicio/001-tablatura.md) — editor de pauta com compasso, afinação, técnicas e leitura na sessão.
2. [002 — Braço: escalas, acordes e graus](003-material-do-exercicio/002-braco-escalas-e-acordes.md) — desenho automático com graus destacados e ferramenta "Braço e escalas" na prática.
3. [003 — Regiões do braço](003-material-do-exercicio/003-regioes-do-braco.md) — faixa de casas, CAGED e notas por corda.
4. [004 — Desenho manual no braço](003-material-do-exercicio/004-desenho-manual.md) — marcar casas à mão com nome próprio.
5. [005 — Áudios de apoio por link](003-material-do-exercicio/005-audios-de-apoio.md) — backing tracks e referências tocadas na sessão quando possível.

### 004 — Progresso

Mostra ao guitarrista o que evoluiu e à equipe se o produto funciona. Os dados (sessões concluídas e registros de andamento) já são gravados desde o MVP; esta onda os transforma em telas e métricas. Vem aqui porque JTBD-8 é prioridade B e depende de semanas de uso acumulado para ter valor.

1. [001 — Tela de progresso da semana](004-progresso/001-tela-de-progresso.md) — minutos, sessões, minutos por dia e evolução por exercício rumo ao alvo.
2. [002 — Semanas anteriores](004-progresso/002-semanas-anteriores.md) — navegar entre semanas passadas.
3. [003 — Métricas de uso para a equipe](004-progresso/003-metricas-de-uso.md) — eventos anônimos e os quatro sinais M-1 a M-4.

### 005 — Conta e idiomas

Prepara o lançamento aberto: inglês (exigido pela restrição C-6), exportação de dados e exclusão de conta (Lei Geral de Proteção de Dados). Vem antes da galeria comunitária porque publicar conteúdo para estranhos exige que a exclusão de conta e a política de dados já funcionem.

1. [001 — Interface em inglês](005-conta-e-idiomas/001-idioma-ingles.md) — português e inglês, idioma por conta, conteúdo da equipe traduzido.
2. [002 — Exportar meus dados](005-conta-e-idiomas/002-exportar-dados.md) — arquivo com tudo o que o produto guarda sobre o usuário.
3. [003 — Excluir conta](005-conta-e-idiomas/003-excluir-conta.md) — apagar tudo com confirmação explícita, sem afetar cópias de terceiros.

### 006 — Galeria comunitária

Usuários publicam os próprios planos e copiam os de outros (JTBD-9 e JTBD-10, prioridade B). A denúncia e a moderação pela equipe estão na mesma onda de propósito: a galeria distribui links de terceiros sem análise prévia (Q-1, o maior risco do escopo), então a onda só vai ao público inteira.

1. [001 — Publicar plano na galeria](006-galeria-comunitaria/001-publicar-plano.md) — publicar com aviso exato do que se torna público.
2. [002 — Atualizar e retirar publicação](006-galeria-comunitaria/002-gerenciar-publicacao.md) — retrato publicado, alterações não publicadas, retirar e republicar.
3. [003 — Denunciar publicação](006-galeria-comunitaria/003-denunciar-publicacao.md) — denúncia com motivo, entrega garantida à equipe.
4. [004 — Moderação pela equipe](006-galeria-comunitaria/004-moderacao-pela-equipe.md) — retirar e restaurar publicações por fora do produto, com registro.

### 007 — Ferramentas de microfone

Afinador e gravador (JTBD-11 e JTBD-12, prioridade C). Ficam por último porque são os trabalhos de menor prioridade, têm as exigências de precisão de áudio mais difíceis e não bloqueiam nada do resto do produto.

1. [001 — Afinador](007-ferramentas-de-microfone/001-afinador.md) — nota, frequência e desvio, seguindo a afinação do exercício.
2. [002 — Gravador de trechos](007-ferramentas-de-microfone/002-gravador.md) — gravar, ouvir, manter ou descartar, só no dispositivo.

## How to use this folder

Work through waves in order, and files in order within a wave. Open a file, copy the block under **Prompt**, and paste it after `/speckit.specify`. Each wave is shippable on its own — finish one before starting the next.

## Coverage map

### guitar-ritual/

Os requisitos de um mesmo grupo podem estar em mais de um arquivo; o identificador entre parênteses mostra qual parte foi para onde.

#### 00-overview.md

| Source section | Covered by |
|---|---|
| § 1 Visão | Not sliced — contexto; a frase de visão está na tela de entrada de 001-mvp/001-esqueleto.md |
| § 2 Problema | Not sliced — motivação; orienta a ordem das ondas |
| § 3 Público-alvo | Not sliced — detalhado em 01-personas-and-jobs.md |
| § 4 Escopo da primeira versão | Not sliced — agrupador de 4.1 e 4.2 |
| § 4.1 Dentro do escopo | Not sliced — resumo; cada área está nas linhas de FR abaixo |
| § 4.2 Fora do escopo | Not sliced — exclusões; citadas nas fronteiras de escopo dos arquivos |
| § 5 Métricas de sucesso | 004-progresso/003-metricas-de-uso.md |
| § 6 Restrições | 001-mvp/001-esqueleto.md (C-4, C-5, C-7, C-8); 001-mvp/002-entrada-com-google.md (C-1); 001-mvp/004-trechos-de-video.md (C-2); 003-material-do-exercicio/005-audios-de-apoio.md (C-3); 005-conta-e-idiomas/001-idioma-ingles.md (C-6) |
| § 7 Contexto | Not sliced — produto independente, sem integração a migrar |
| § 8 Mapa dos arquivos | Not sliced — navegação |

#### 01-personas-and-jobs.md

| Source section | Covered by |
|---|---|
| § 1 Personas primárias | Not sliced — agrupador |
| § P-1 A iniciante | 002-planos-prontos/002-galeria-de-planos-prontos.md, 002-planos-prontos/003-copiar-plano.md |
| § P-2 O autodidata intermediário | Not sliced — persona de referência; orienta 001-mvp/004, 007, 008 e a onda 003 |
| § P-3 A avançada ou profissional | Not sliced — orienta a onda 003 e 003-material-do-exercicio/004-desenho-manual.md |
| § P-4 Quem compartilha | 006-galeria-comunitaria/001-publicar-plano.md, 006-galeria-comunitaria/002-gerenciar-publicacao.md |
| § 2 Personas secundárias | Not sliced — agrupador |
| § P-5 A equipe do produto | 001-mvp/009-exercicios-modelo.md, 006-galeria-comunitaria/004-moderacao-pela-equipe.md |
| § 3 Trabalhos a realizar | Not sliced — prioridades A/B/C usadas para ordenar as ondas |
| § 4 Usuários de borda | 001-mvp/001-esqueleto.md (celular, teclado); 003-material-do-exercicio/002-braco-escalas-e-acordes.md (canhotos, daltonismo); 003-material-do-exercicio/001-tablatura.md (teclado na pauta); 007-ferramentas-de-microfone/001-afinador.md e 002-gravador.md (sem microfone); 001-mvp/003-biblioteca-de-exercicios.md (usuário intensivo) |

#### 02-user-journeys.md

| Source section | Covered by |
|---|---|
| § J-1 Primeiro acesso e entrada | 001-mvp/002-entrada-com-google.md |
| § J-2 Começar por um plano pronto | 002-planos-prontos/002-galeria-de-planos-prontos.md, 002-planos-prontos/003-copiar-plano.md |
| § J-3 Criar um exercício completo | 001-mvp/003-biblioteca-de-exercicios.md, 001-mvp/004-trechos-de-video.md, onda 003-material-do-exercicio |
| § J-4 Montar o plano da semana | 001-mvp/005-plano-semanal.md |
| § J-5 Praticar a sessão do dia | 001-mvp/006-sessao-do-dia.md, 001-mvp/007-player-de-trechos.md, 001-mvp/008-metronomo-e-andamento-limpo.md |
| § J-6 Acompanhar o progresso | 004-progresso/001-tela-de-progresso.md |
| § J-7 Publicar um plano na galeria | 006-galeria-comunitaria/001-publicar-plano.md, 006-galeria-comunitaria/002-gerenciar-publicacao.md |
| § J-8 Encontrar e copiar um plano de outra pessoa | 002-planos-prontos/003-copiar-plano.md, 006-galeria-comunitaria/001-publicar-plano.md |
| § J-9 Denunciar um plano | 006-galeria-comunitaria/003-denunciar-publicacao.md, 006-galeria-comunitaria/004-moderacao-pela-equipe.md |
| § J-10 Usar afinador e gravador pela primeira vez | 007-ferramentas-de-microfone/001-afinador.md, 007-ferramentas-de-microfone/002-gravador.md |
| § J-11 Sair e encerrar a conta | 001-mvp/002-entrada-com-google.md (sair), 005-conta-e-idiomas/003-excluir-conta.md |

#### 03-functional-requirements.md

| Source section | Covered by |
|---|---|
| § FR-1 Acesso e conta | 001-mvp/002-entrada-com-google.md (1.1–1.10, 1.12, 1.13); 001-mvp/001-esqueleto.md (links de 1.2); 005-conta-e-idiomas/003-excluir-conta.md (1.11); 005-conta-e-idiomas/002-exportar-dados.md (1.14) |
| § FR-2 Biblioteca de exercícios | 001-mvp/003-biblioteca-de-exercicios.md (2.1–2.6, 2.8); 001-mvp/009-exercicios-modelo.md (2.7); 001-mvp/005-plano-semanal.md (2.9); 001-mvp/008-metronomo-e-andamento-limpo.md (2.10) |
| § FR-3 Editor de exercício: informações gerais | 001-mvp/003-biblioteca-de-exercicios.md |
| § FR-4 Editor de exercício: trechos de vídeo | 001-mvp/004-trechos-de-video.md; 001-mvp/007-player-de-trechos.md (4.7) |
| § FR-5 Editor de exercício: áudios | 003-material-do-exercicio/005-audios-de-apoio.md |
| § FR-6 Editor de exercício: tablatura | 003-material-do-exercicio/001-tablatura.md |
| § FR-7 Editor de exercício: braço da guitarra | Not sliced — agrupador das quatro subseções abaixo |
| § FR-7 Conteúdo | 003-material-do-exercicio/002-braco-escalas-e-acordes.md; 003-material-do-exercicio/004-desenho-manual.md (modo manual de 7.1) |
| § FR-7 Graus | 003-material-do-exercicio/002-braco-escalas-e-acordes.md |
| § FR-7 Região e apresentação | 003-material-do-exercicio/002-braco-escalas-e-acordes.md (7.17–7.20, braço todo); 003-material-do-exercicio/003-regioes-do-braco.md (7.13–7.16) |
| § FR-7 Desenho manual | 003-material-do-exercicio/004-desenho-manual.md |
| § FR-8 Plano de estudos | Not sliced — agrupador das duas subseções abaixo |
| § FR-8 Planos | 002-planos-prontos/001-varios-planos.md (8.1, 8.3, 8.4); 001-mvp/005-plano-semanal.md e 002-planos-prontos/002-galeria-de-planos-prontos.md (8.2); 006-galeria-comunitaria/002-gerenciar-publicacao.md (indicação de publicado em 8.4) |
| § FR-8 Semana e blocos | 001-mvp/005-plano-semanal.md (ferramentas de 8.13 entram também em 003/002, 007/001, 007/002) |
| § FR-9 Sessão de prática | Not sliced — agrupador das quatro subseções abaixo |
| § FR-9 Estrutura | 001-mvp/006-sessao-do-dia.md |
| § FR-9 Cronômetro | 001-mvp/006-sessao-do-dia.md |
| § FR-9 Material do exercício | 001-mvp/007-player-de-trechos.md (9.10, 9.12–9.15); 003-material-do-exercicio/001-tablatura.md (9.11); 003-material-do-exercicio/005-audios-de-apoio.md (9.16); 001-mvp/008-metronomo-e-andamento-limpo.md (9.17) |
| § FR-9 Encerramento | 001-mvp/006-sessao-do-dia.md |
| § FR-10 Metrônomo | 001-mvp/008-metronomo-e-andamento-limpo.md |
| § FR-11 Afinador | 007-ferramentas-de-microfone/001-afinador.md |
| § FR-12 Braço e escalas na prática | 003-material-do-exercicio/002-braco-escalas-e-acordes.md |
| § FR-13 Gravador | 007-ferramentas-de-microfone/002-gravador.md |
| § FR-14 Registro de andamento e progresso | 001-mvp/008-metronomo-e-andamento-limpo.md (14.1–14.4); 004-progresso/001-tela-de-progresso.md (14.5–14.9, 14.11); 004-progresso/002-semanas-anteriores.md (14.10) |
| § FR-15 Galeria pública | Not sliced — agrupador das duas subseções abaixo |
| § FR-15 Publicar | 006-galeria-comunitaria/001-publicar-plano.md (15.1–15.4); 006-galeria-comunitaria/002-gerenciar-publicacao.md (15.12, 15.13) |
| § FR-15 Encontrar e copiar | 002-planos-prontos/002-galeria-de-planos-prontos.md (15.5–15.8); 002-planos-prontos/003-copiar-plano.md (15.9–15.11, 15.14, 15.15); 006-galeria-comunitaria/001-publicar-plano.md (15.16, filtro equipe × usuários de 15.6) |
| § FR-16 Conteúdo da equipe | 001-mvp/009-exercicios-modelo.md (16.1, 16.5); 002-planos-prontos/002-galeria-de-planos-prontos.md (16.2, 16.3, 16.5); 005-conta-e-idiomas/001-idioma-ingles.md (16.4) |
| § FR-17 Denúncias | 006-galeria-comunitaria/003-denunciar-publicacao.md (17.1–17.5, 17.8); 006-galeria-comunitaria/004-moderacao-pela-equipe.md (17.6, 17.7) |
| § FR-18 Idioma | 005-conta-e-idiomas/001-idioma-ingles.md |

#### 04-data-model.md

| Source section | Covered by |
|---|---|
| § 1 Visão geral | Not sliced — diagrama; cada entidade está mapeada abaixo |
| § 2 Entidades | Not sliced — agrupador |
| § DM-1 Usuário | 001-mvp/002-entrada-com-google.md (idioma em 005/001, plano ativo em 002/001) |
| § DM-2 Exercício | 001-mvp/003-biblioteca-de-exercicios.md (origem em 001-mvp/009, afinação em 003/001) |
| § DM-3 Trecho de vídeo | 001-mvp/004-trechos-de-video.md |
| § DM-4 Áudio | 003-material-do-exercicio/005-audios-de-apoio.md |
| § DM-5 Tablatura | 003-material-do-exercicio/001-tablatura.md |
| § DM-6 Desenho do braço | 003-material-do-exercicio/002-braco-escalas-e-acordes.md, 003-regioes-do-braco.md, 004-desenho-manual.md |
| § DM-7 Plano | 001-mvp/005-plano-semanal.md, 002-planos-prontos/001-varios-planos.md |
| § DM-8 Bloco | 001-mvp/005-plano-semanal.md |
| § DM-9 Estado da sessão do dia | 001-mvp/006-sessao-do-dia.md |
| § DM-10 Sessão concluída | 001-mvp/006-sessao-do-dia.md, 004-progresso/001-tela-de-progresso.md |
| § DM-11 Registro de andamento | 001-mvp/008-metronomo-e-andamento-limpo.md, 004-progresso/001-tela-de-progresso.md |
| § DM-12 Publicação | 002-planos-prontos/002-galeria-de-planos-prontos.md, 006-galeria-comunitaria/001-publicar-plano.md |
| § DM-13 Denúncia | 006-galeria-comunitaria/003-denunciar-publicacao.md |
| § DM-14 Gravação | 007-ferramentas-de-microfone/002-gravador.md |
| § 3 Ciclos de vida | 006-galeria-comunitaria/002-gerenciar-publicacao.md, 006-galeria-comunitaria/004-moderacao-pela-equipe.md (publicação); 001-mvp/006-sessao-do-dia.md (bloco na sessão) |
| § 4 Regras de integridade | 002-planos-prontos/001-varios-planos.md (DR-1); 001-mvp/005-plano-semanal.md (DR-2, DR-3, DR-8); 001-mvp/008-metronomo-e-andamento-limpo.md (DR-3); 006-galeria-comunitaria/002-gerenciar-publicacao.md (DR-4); 002-planos-prontos/003-copiar-plano.md (DR-5); 005-conta-e-idiomas/003-excluir-conta.md (DR-6); 006-galeria-comunitaria/001-publicar-plano.md (DR-7) |

#### 05-integrations.md

| Source section | Covered by |
|---|---|
| § INT-1 Provedor de identidade | 001-mvp/002-entrada-com-google.md |
| § INT-2 Plataforma de vídeo | 001-mvp/004-trechos-de-video.md, 001-mvp/007-player-de-trechos.md |
| § INT-3 Áudios externos | 003-material-do-exercicio/005-audios-de-apoio.md |
| § INT-4 Microfone do dispositivo | 007-ferramentas-de-microfone/001-afinador.md, 007-ferramentas-de-microfone/002-gravador.md |
| § INT-5 Armazenamento no dispositivo | 007-ferramentas-de-microfone/002-gravador.md |
| § INT-6 Canal de denúncias | 006-galeria-comunitaria/003-denunciar-publicacao.md |
| § INT-7 Operação da equipe | 001-mvp/009-exercicios-modelo.md (carregar modelos); 002-planos-prontos/002-galeria-de-planos-prontos.md (carregar planos prontos); 006-galeria-comunitaria/004-moderacao-pela-equipe.md (retirar, restaurar, consultar) |
| § INT-8 Medição de uso | 004-progresso/003-metricas-de-uso.md |

#### 06-non-functional-requirements.md

| Source section | Covered by |
|---|---|
| § NFR-1 Desempenho | 001-mvp/001-esqueleto.md (1.1); 001-mvp/006-sessao-do-dia.md e 007-player-de-trechos.md (1.2); 001-mvp/005-plano-semanal.md (1.3); 001-mvp/003-biblioteca-de-exercicios.md e 002-planos-prontos/002-galeria-de-planos-prontos.md (1.4) |
| § NFR-2 Escala e disponibilidade | 001-mvp/001-esqueleto.md (2.1, 2.4, 2.6); 001-mvp/003, 002-planos-prontos/001, 004-progresso/002 (2.2); 002-planos-prontos/002 (2.3); 006-galeria-comunitaria/003 (2.5) |
| § NFR-3 Segurança | 001-mvp/001-esqueleto.md (3.1); 001-mvp/002-entrada-com-google.md (3.2–3.4); 003-material-do-exercicio/005 e 006-galeria-comunitaria/001 (3.5); 001-mvp/009 e 006-galeria-comunitaria/004 (3.6); 002-planos-prontos/003, 006-galeria-comunitaria/001, 006-galeria-comunitaria/003 (3.7) |
| § NFR-4 Privacidade | 001-mvp/002 (4.1, 4.2); 006-galeria-comunitaria/001 (4.3); 007-ferramentas-de-microfone/001 (4.4); 005-conta-e-idiomas/002 e 003 (4.5); 004-progresso/003 (4.6); 006-galeria-comunitaria/003 (4.7) |
| § NFR-5 Acessibilidade | 001-mvp/001-esqueleto.md (base), com cenários específicos em cada arquivo; 003-material-do-exercicio/001, 002, 004 (5.4, 5.5) |
| § NFR-6 Internacionalização | 001-mvp/001-esqueleto.md (catálogo de textos); 005-conta-e-idiomas/001-idioma-ingles.md |
| § NFR-7 Observabilidade | 001-mvp/001 (7.2); 001-mvp/002 (7.3, entrada); 004-progresso/003 (7.1); 006-galeria-comunitaria/003 (7.3, denúncias); 001-mvp/009 e 006-galeria-comunitaria/004 (7.4) |
| § NFR-8 Conformidade | 001-mvp/001 (8.2); 005-conta-e-idiomas/002 (8.1); 006-galeria-comunitaria/004 (8.4); 001-mvp/002 e 001-mvp/004 (8.5); 8.3 e 8.6 not sliced — conteúdo dos termos de uso, fora do produto (Q-2, Q-12) |
| § NFR-9 Precisão de tempo e de áudio | 001-mvp/008 (9.1, 9.2, 9.7); 001-mvp/006 (9.3); 001-mvp/007 (9.6); 007-ferramentas-de-microfone/001 (9.4, 9.5) |

#### 07-architecture-overview.md

| Source section | Covered by |
|---|---|
| § 1 Princípio de divisão | Not sliced — orientação para `/speckit.plan`; o efeito visível ("a prática nunca trava") está em 001-mvp/006 e 008 |
| § 2 Diagrama | Not sliced — orientação para `/speckit.plan` |
| § 3 Componentes no dispositivo | Not sliced — agrupador |
| § Interface | Not sliced — orientação para `/speckit.plan` |
| § Motor de prática | Not sliced — orientação para `/speckit.plan`; comportamento em 001-mvp/006 |
| § Áudio local | Not sliced — orientação para `/speckit.plan`; comportamento em 001-mvp/008 e onda 007 |
| § Gravações locais | Not sliced — orientação para `/speckit.plan`; comportamento em 007-ferramentas-de-microfone/002 |
| § 4 Componentes da parte central | Not sliced — orientação para `/speckit.plan` |
| § 5 Padrões de comunicação | Not sliced — orientação para `/speckit.plan`; efeitos visíveis em 001-mvp/005 (gravação em segundo plano), 002-planos-prontos/003 (tudo ou nada), 006-galeria-comunitaria/003 (entrega garantida) |
| § 6 Fronteiras de confiança | Not sliced — orientação para `/speckit.plan`; efeitos em 003-material-do-exercicio/005 e 006-galeria-comunitaria/001 |
| § 7 Decisões deixadas para o projeto técnico | Not sliced — pertence a `/speckit.plan` |

#### 08-edge-cases-and-error-handling.md

| Source section | Covered by |
|---|---|
| § Princípios | Not sliced — aplicados em todos os arquivos ("a prática nunca trava" em 001-mvp/006 e 007) |
| § 1 Acesso | 001-mvp/002-entrada-com-google.md (EC-1.1–1.4, 1.6, 1.7); 001-mvp/006-sessao-do-dia.md (EC-1.5) |
| § 2 Exercícios | 001-mvp/003 (EC-2.1, 2.9, 2.10); 001-mvp/004 (EC-2.2); 001-mvp/007 (EC-2.3); 003-material-do-exercicio/005 (EC-2.4, 2.5); 003-material-do-exercicio/001 (EC-2.6, 2.8); 003-material-do-exercicio/002 e 003 (EC-2.7); 003-material-do-exercicio/004 (EC-2.8) |
| § 3 Plano | 001-mvp/005-plano-semanal.md (EC-3.1–3.5, 3.8); 002-planos-prontos/001 (EC-3.6); 006-galeria-comunitaria/002 (EC-3.7) |
| § 4 Sessão de prática | 001-mvp/006 (EC-4.1–4.4, 4.8, 4.9); 001-mvp/007 (EC-4.5, 4.12); 001-mvp/008 (EC-4.6, 4.7, 4.10, 4.11) |
| § 5 Conexão | 001-mvp/001 (EC-5.4); 001-mvp/005 (EC-5.2, 5.3); 001-mvp/006 (EC-5.1) |
| § 6 Microfone, afinador e gravador | 007-ferramentas-de-microfone/001-afinador.md (EC-6.1–6.5); 007-ferramentas-de-microfone/002-gravador.md (EC-6.1–6.3, 6.6–6.8) |
| § 7 Progresso | 004-progresso/001-tela-de-progresso.md |
| § 8 Galeria | 002-planos-prontos/002 (EC-8.2); 002-planos-prontos/003 (EC-8.3–8.5); 001-mvp/004 e 003-material-do-exercicio/005 (EC-8.6); 006-galeria-comunitaria/001 (EC-8.1, 8.7, 8.11); 006-galeria-comunitaria/002 (EC-8.8); 006-galeria-comunitaria/003 (EC-8.9, 8.10) |
| § 9 Idioma | 005-conta-e-idiomas/001-idioma-ingles.md |

#### 09-assumptions-and-open-questions.md

| Source section | Covered by |
|---|---|
| § 1 Decisões confirmadas na entrevista | Not sliced — já refletidas nas restrições e nos arquivos |
| § 2 Premissas | Not sliced — cada premissa está incorporada no arquivo que a usa; confirmar antes da onda correspondente |
| § 3 Questões em aberto | Not sliced — listadas em [Open questions](#open-questions) com o arquivo que cada uma bloqueia |
| § 4 Divergências entre o design e esta especificação | Not sliced — lacunas de design; G-2, G-3, G-4 precisam de telas antes das ondas 001–002, G-5 antes da 007, G-6 antes da 005 |

#### 10-glossary.md

| Source section | Covered by |
|---|---|
| Glossário (documento inteiro) | Not sliced — referência |

## Open questions

1. **Q-1 — Operação da equipe sem telas** (canal de denúncias, ferramenta de retirada e carga, responsáveis, prazo) → gate de 001-mvp/009, 002-planos-prontos/002 e de toda a onda 006. Maior risco do escopo.
2. **Q-2 — Textos dos termos de uso e da política de privacidade** → 001-mvp/001 (versão provisória possível), 006-galeria-comunitaria/001.
3. **Q-3 — Outros provedores e união de contas** → 001-mvp/002.
4. **Q-4 — Limites por usuário** (exercícios, planos, trechos, compassos, publicações) → 001-mvp/003, 003-material-do-exercicio/001, 006-galeria-comunitaria/001.
5. **Q-5 — Lista de assuntos da galeria** → 002-planos-prontos/002.
6. **Q-6 — Ordenação por popularidade** → 002-planos-prontos/002.
7. **Q-7 — Aviso de atualização do original a quem copiou** → 002-planos-prontos/003, 006-galeria-comunitaria/002.
8. **Q-8 / A-12 — Duração máxima e sincronização das gravações** → 007-ferramentas-de-microfone/002.
9. **Q-9 — CAGED como região ou digitação exata** → 003-material-do-exercicio/003.
10. **Q-10 — Verificação de links de vídeo e áudio** → 001-mvp/004, 003-material-do-exercicio/005.
11. **Q-11 — Legislações além da brasileira** → 005-conta-e-idiomas/002 e 003.
12. **Q-12 — Idade mínima** → 001-mvp/002, onda 006.
13. **Q-13 — Ocultação automática após denúncias** → 006-galeria-comunitaria/003.
14. **Q-14 — Metas numéricas de M-1 a M-4** → 004-progresso/003.
15. **Q-15 — Números de NFR-1, NFR-2 e NFR-9 como critério de aceite** → 001-mvp/001, 006, 007, 008; 007-ferramentas-de-microfone/001.
16. **Q-16 — Dias seguidos de estudo** → 004-progresso/001.
17. **Q-17 — Sessão de outro dia e mais de uma sessão por dia** → 001-mvp/006, 004-progresso/001.
18. **Q-18 — Volume e autoria do conteúdo da equipe no lançamento** → 001-mvp/009, 002-planos-prontos/002.
19. **Q-19 — Tema claro além do escuro** → 001-mvp/001 (não bloqueia; decidir antes do design final).
20. **Restrição C-6 (dois idiomas no lançamento)** — o inglês está na onda 005, conforme a calibração. Se o lançamento público acontecer antes da onda 005, mover 005-conta-e-idiomas/001 para antes do lançamento.
