# 003-material-do-exercicio / 003 — Regiões do braço

**Source:** [§ FR-7 Região e apresentação](../../guitar-ritual/03-functional-requirements.md#região-e-apresentação), [§ DM-6 Desenho do braço](../../guitar-ritual/04-data-model.md#dm-6-desenho-do-braço), [§ 2 Exercícios](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercícios)

**Prerequisites:** 003-material-do-exercicio/002-braco-escalas-e-acordes.

## Prompt

> Estudar uma escala no braço inteiro é confuso; o guitarrista quer recortar a região que está trabalhando. Além do braço todo (casas 0 a 17), o usuário escolhe três outras regiões para o desenho do exercício. Em faixa de casas, define a primeira e a última casa entre 0 e 17. Em CAGED, escolhe a forma — C, A, G, E ou D — e o sistema mostra a região correspondente em torno da tônica, informando as casas abrangidas. Em notas por corda, escolhe a posição: escalas de sete notas usam três notas por corda e pentatônicas usam duas; a opção fica indisponível para acordes e para a escala blues. A região faz parte da configuração guardada e é restaurada ao reabrir o exercício; na prática, o braço é recortado conforme a região, com no mínimo cinco casas mostradas.
>
> Cenários: quando o usuário escolhe G maior, CAGED forma E, o braço mostra a região em torno da tônica na casa 3 e a linha de estado informa as casas abrangidas. Quando escolhe faixa de casas 5 a 8 com uma escala que tem poucas notas ali, só essas notas aparecem; se nenhuma, a linha de estado diz "nenhuma nota marcada". Quando muda de pentatônica menor para blues com "notas por corda" selecionado, a opção fica indisponível e a região volta a uma opção válida, com aviso. Quando escolhe um acorde, "notas por corda" não é oferecido.

## Scope boundary

Não inclui digitação exata de cada forma CAGED — só a região aproximada, até a decisão de Q-9.

## Open questions

- CAGED como região de casas (design) ou como digitação exata de cada forma (Q-9)?
