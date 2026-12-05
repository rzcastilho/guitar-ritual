# Guitar Ritual Constitution

## Core Principles

### I. A prática nunca trava

A sessão de prática MUST continuar funcionando quando vídeo, áudio externo, microfone ou conexão
falham. Cronômetro, metrônomo, tablatura, braço, afinador e gravador MUST operar sem conexão
depois que a sessão foi carregada. Fatos produzidos durante a prática (bloco concluído, andamento
registrado, sessão concluída, estado da sessão do dia) MUST ser enfileirados no dispositivo,
mostrados como pendentes e reenviados ao reconectar, sem duplicar nem perder registros.
Mensagens de falha MUST dizer o que aconteceu e o que fazer, sem códigos de erro.

**Racional:** o produto existe para que o guitarrista pratique em vez de procurar material; uma
falha periférica que interrompe a prática anula o propósito (`08-edge-cases-and-error-handling.md`,
Princípios e § 5).

### II. Dados duráveis no servidor, tempo e áudio no dispositivo

Contas, exercícios, planos, histórico, galeria, denúncias e conteúdo da equipe MUST ter o servidor
como fonte da verdade. Tudo que depende de tempo preciso ou de áudio local (cronômetro, metrônomo,
afinador, gravador, controle do player) MUST rodar no dispositivo e MUST NOT depender de ida e
volta ao servidor por evento. O cliente envia ao servidor apenas fatos duráveis. A parte central
MUST conferir a quem pertence cada dado em toda chamada; um usuário só lê e altera os próprios
dados, e conteúdo de terceiros só é acessível por publicações da galeria.

**Racional:** é a divisão de responsabilidades definida em `07-architecture-overview.md`; latência
de rede é incompatível com NFR-9, e a autorização por dono é exigida por NFR-3.3.

### III. Precisão de tempo e de áudio (NÃO NEGOCIÁVEL)

O metrônomo MUST manter o intervalo entre cliques dentro de 5 ms do andamento definido, inclusive
com a aba em segundo plano e vídeo tocando, e MUST NOT acumular desvio de um clique ou mais em
10 minutos. O cronômetro MUST mostrar o tempo correto ao voltar de segundo plano ou de tela
bloqueada. O afinador MUST detectar as seis cordas nas três afinações suportadas com erro inferior
a 3 centésimos e reagir em menos de 200 ms. Trechos de vídeo MUST começar e parar ou repetir a
menos de 1 s dos limites definidos. Cada um desses limites MUST ter verificação automatizada ou
procedimento de medição documentado antes de a funcionalidade ser considerada pronta.

**Racional:** "uma ferramenta de estudo musical com tempo impreciso é pior do que nenhuma"
(NFR-9). Os números são propostas da especificação (Q-15) e podem ser ajustados por emenda, nunca
ignorados.

### IV. Privacidade e conteúdo não confiável

O áudio do microfone MUST NOT sair do dispositivo; gravações MUST ficar só no armazenamento local
e MUST NOT ser enviadas, publicadas, exportadas nem copiadas com planos. O produto MUST coletar do
provedor apenas nome, e-mail e foto, e o e-mail MUST NOT ser exibido a outros usuários. Notas de
bloco, registros de andamento, sessões e e-mail MUST NOT fazer parte de publicações. Todo texto e
endereço informado por usuários MUST ser tratado como não confiável e exibido como texto simples;
endereços de áudio só com protocolo seguro. Medição de uso MUST NOT conter conteúdo de exercícios,
notas ou planos. A identidade do denunciante MUST NOT ser mostrada ao autor.

**Racional:** NFR-3.5, NFR-4 e a decisão de não receber áudio (C-3); a galeria distribui conteúdo
de terceiros sem análise prévia.

### V. Acessível e bilíngue por construção

Toda tela MUST atender WCAG 2.x nível AA: operação completa por teclado com foco visível, nome
acessível em todo controle, estado de alternâncias anunciado, contraste mínimo de 4,5:1, alvos de
toque de 44 pontos (exceto células de tablatura e braço, que têm alternativa por teclado) e
respeito a movimento reduzido. Nenhuma informação MUST depender só de cor. Todas as telas MUST
funcionar de 320 a 1920 pontos de largura. Nenhum texto de interface MUST ficar fixo no código:
todo texto vem de catálogo, com plural e interpolação corretos em português e inglês, e incluir um
terceiro idioma MUST exigir apenas novos textos.

**Racional:** NFR-5 e NFR-6; acessibilidade e internacionalização adicionadas depois custam
retrabalho em todas as telas já entregues.

### VI. Especificação agnóstica, decisão técnica no plano

Arquivos de especificação (`spec.md`, prompts em `specs/autonomous/breakdown/`) MUST descrever
comportamento observável, sem framework, linguagem ou fornecedor, exceto as restrições fixadas na
fonte (Google como provedor, YouTube como plataforma de vídeo). Decisões técnicas MUST ficar em
`plan.md` e MUST respeitar a seção Stack Tecnológico desta constituição. A solução MUST ser a mais
simples que atende a escala alvo (um nó, até mil usuários e cem simultâneos); complexidade além
disso MUST ser justificada no plano.

**Racional:** mantém as especificações válidas se a stack mudar por emenda, e evita infraestrutura
dimensionada para uma escala que o produto não tem.

## Stack Tecnológico

Obrigatório para todo `plan.md`. Desvios exigem emenda desta constituição.

| Área | Escolha obrigatória |
|---|---|
| Backend | Elixir + Phoenix, organizado em contexts por componente da arquitetura lógica |
| Banco de dados | PostgreSQL; busca da galeria com recursos nativos de busca textual |
| Telas de CRUD | Phoenix LiveView: Plano, Exercícios, Galeria, Progresso, menu de conta |
| Motor de prática | TypeScript no cliente, montado como hook LiveView com `phx-update="ignore"`, usando os callbacks `disconnected`/`reconnected`; MUST NOT depender de ida e volta ao servidor por evento |
| Metrônomo | Web Audio API com agendamento antecipado no relógio de áudio; `setInterval`/`setTimeout` MUST NOT marcar cliques |
| Afinador | AudioWorklet + detecção de altura (YIN ou McLeod), processada no dispositivo |
| Gravador | MediaRecorder + IndexedDB; gravações nunca saem do dispositivo |
| Vídeo | YouTube IFrame Player API (início, fim, repetição, velocidade) |
| Fila offline | IndexedDB para fatos pendentes (bloco concluído, andamento registrado, sessão concluída, estado do dia), com reenvio ao reconectar e idempotência no servidor |
| Editores de tablatura e braço | Componentes de cliente com resposta imediata e gravação em segundo plano |
| Teoria musical | Módulo TypeScript único (escalas, acordes, graus, CAGED, notas por corda, afinações), compartilhado entre editor e sessão |
| Tarefas em segundo plano | Oban, com reenvio até confirmação (encaminhamento de denúncias, eventos de medição) |
| Identidade | OAuth com Google; conta identificada por provedor + identificador no provedor, nunca por e-mail |
| Idiomas | Gettext no servidor e catálogo de textos no cliente, PT e EN |
| Implantação | Um nó de aplicação + PostgreSQL gerenciado, comunicação cifrada, cópia de segurança diária com recuperação testada |

Versões de bibliotecas são fixadas em lockfiles e escolhidas no plano da primeira funcionalidade
(`001-mvp/001-esqueleto`).

## Fluxo de Desenvolvimento e Portões de Qualidade

- Funcionalidades seguem a ordem de `specs/autonomous/breakdown/README.md`: ondas em ordem, arquivos
  em ordem dentro da onda. Uma onda MUST estar entregável antes de a seguinte começar.
- Cada funcionalidade percorre `/speckit-specify` → `/speckit-clarify` (quando houver ambiguidade)
  → `/speckit-plan` → `/speckit-tasks` → `/speckit-implement`.
- O "Constitution Check" do plano MUST verificar os princípios I a VI e a stack. Violações MUST ser
  registradas na tabela de complexidade com justificativa, ou o plano é recusado.
- Lógica de domínio no servidor MUST ter testes automatizados; o módulo de teoria musical e o motor
  de prática MUST ter testes automatizados no cliente, incluindo os cenários de aceite da spec.
- Funcionalidades que tocam tempo ou áudio MUST demonstrar os limites do Princípio III antes do
  merge.
- Revisão de PR MUST conferir acessibilidade (Princípio V) e exposição de dados (Princípio IV) em
  toda tela nova.
- A onda 006 (galeria comunitária) MUST NOT ir ao público sem denúncia e moderação pela equipe
  prontas.

## Governance

Esta constituição prevalece sobre qualquer outra prática do projeto. Emendas são feitas por PR que
altera `.specify/memory/constitution.md`, com justificativa, avaliação de impacto nas
funcionalidades já planejadas e plano de migração quando um princípio ou a stack mudarem.

Versionamento semântico: MAJOR para remoção ou redefinição incompatível de princípio ou troca de
item da stack; MINOR para princípio ou seção nova ou orientação materialmente ampliada; PATCH para
esclarecimentos e redação.

Todo plano e todo PR MUST verificar conformidade. A especificação de produto em
`specs/autonomous/guitar-ritual/` é a referência de comportamento; números de requisitos não
funcionais citados aqui seguem a versão confirmada dela.

**Version**: 1.0.0 | **Ratified**: 2026-12-04 | **Last Amended**: 2026-12-04
