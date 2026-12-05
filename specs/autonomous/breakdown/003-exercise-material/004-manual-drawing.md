# 003-material-do-exercicio / 004 — Desenho manual no braço

**Source:** [§ FR-7 Desenho manual](../../guitar-ritual/03-functional-requirements.md#desenho-manual), [§ FR-7 Conteúdo](../../guitar-ritual/03-functional-requirements.md#conteúdo), [§ DM-6 Desenho do braço](../../guitar-ritual/04-data-model.md#dm-6-desenho-do-braço), [§ 2 Exercícios](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercícios)

**Prerequisites:** 003-material-do-exercicio/002-braco-escalas-e-acordes.

## Prompt

> A guitarrista avançada tem desenhos que nenhuma escala pronta descreve — um lick, uma digitação própria, um shape de acorde específico. No editor do braço, ela escolhe o modo "desenho manual". Escolhe o tipo de marca — nota, tônica, terça, quinta, sétima ou destaque — e clica nas casas para aplicá-la; clicar de novo com a mesma marca remove a nota. Dá um nome ao desenho (por exemplo "Lick 1 — Am"), pode partir da configuração automática anterior (a escala ou acorde que estava montado vira marcas manuais editáveis) e pode limpar o braço. Cordas ligadas/desligadas, texto nas notas e espelhamento para canhotos continuam valendo. As marcas têm texto e legenda, nunca só cor, e cada casa é operável pelo teclado, anunciando corda, casa e marca. Reabrir o exercício restaura o modo manual com todas as marcas e o nome. Na prática, a ferramenta "Braço e escalas" mostra o desenho manual identificado pelo nome.
>
> Cenários: quando a usuária parte de "A pentatônica menor" e adiciona uma marca de destaque na casa 7 da terceira corda, o desenho mantém todas as notas da escala e a nova marca. Quando muda a afinação do exercício para meio tom abaixo, as marcas manuais ficam nas mesmas casas e o sistema avisa que as notas resultantes mudaram. Quando clica "Limpar", o braço fica vazio e a linha de estado diz "nenhuma nota marcada".

## Scope boundary

Não inclui reprodução sonora do desenho nem exportação como imagem — não fazem parte da especificação.
