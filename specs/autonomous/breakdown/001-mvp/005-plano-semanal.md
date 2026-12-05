# 001-mvp / 005 — Plano semanal em blocos

**Source:** [§ FR-8 Plano de estudos — Semana e blocos](../../guitar-ritual/03-functional-requirements.md#semana-e-blocos), [§ FR-2 Biblioteca de exercícios](../../guitar-ritual/03-functional-requirements.md#fr-2-biblioteca-de-exercícios), [§ J-4 Montar o plano da semana](../../guitar-ritual/02-user-journeys.md#j-4-montar-o-plano-da-semana), [§ DM-7 Plano](../../guitar-ritual/04-data-model.md#dm-7-plano), [§ DM-8 Bloco](../../guitar-ritual/04-data-model.md#dm-8-bloco), [§ 4 Regras de integridade](../../guitar-ritual/04-data-model.md#4-regras-de-integridade), [§ 3 Plano](../../guitar-ritual/08-edge-cases-and-error-handling.md#3-plano), [§ 5 Conexão](../../guitar-ritual/08-edge-cases-and-error-handling.md#5-conexão)

**Prerequisites:** 001-mvp/003-biblioteca-de-exercicios.

## Prompt

> O guitarrista transforma a biblioteca em uma rotina: um plano de uma semana, de segunda a domingo, que se repete. Na tela Plano, a semana aparece com o dia de hoje marcado (no fuso do usuário). Ele seleciona um dia e aciona um exercício da biblioteca ao lado (com busca por nome, filtro por categoria e atalho para criar exercício); o sistema cria um bloco no fim desse dia e o seleciona. O bloco selecionado mostra categoria, dia e nome, e permite ajustar duração (5 a 120 min), andamento inicial e alvo (40 a 240); esses valores começam iguais aos padrões do exercício e alterá-los vale só para aquele bloco — a tela explica a regra. Cada bloco tem notas pessoais e liga as ferramentas que quer ver na prática (nesta onda, o metrônomo). Blocos sobem e descem no dia, vão para o dia anterior ou seguinte (entrando no fim), são duplicados (a cópia fica abaixo e selecionada) ou removidos. O mesmo exercício pode estar em vários blocos. Dia sem blocos aparece como descanso. A tela mostra total de minutos da semana, dias com estudo e total por dia, atualizados a cada alteração. Tudo é gravado sem botão de salvar, aparecendo na tela imediatamente. "Praticar hoje" leva à sessão do dia.
>
> Sem plano, a tela oferece criar um plano vazio. Nesta onda o usuário tem um único plano, que é o ativo.
>
> Cenários: quando o bloco é o primeiro de segunda, "mover para o dia anterior" e "mover para cima" ficam indisponíveis. Quando um dia passa de 4 horas, o total é destacado sem impedir. Quando o usuário exclui um exercício usado em 3 blocos, a confirmação informa "aparece em 3 blocos" e, confirmada, remove esses blocos. Quando uma gravação falha (ou a conexão cai), a alteração fica na tela marcada como não gravada, é reenviada, e o usuário é avisado se tentar sair ou fechar o navegador.

## Scope boundary

Não inclui vários planos, troca de plano ativo nem começar por plano pronto — ficam em 002-planos-prontos.
