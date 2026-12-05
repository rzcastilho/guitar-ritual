# 003-material-do-exercicio / 001 — Tablatura

**Source:** [§ FR-6 Editor de exercício: tablatura](../../guitar-ritual/03-functional-requirements.md#fr-6-editor-de-exercício-tablatura), [§ FR-9 Sessão de prática — Material do exercício](../../guitar-ritual/03-functional-requirements.md#material-do-exercício), [§ DM-5 Tablatura](../../guitar-ritual/04-data-model.md#dm-5-tablatura), [§ DM-2 Exercício](../../guitar-ritual/04-data-model.md#dm-2-exercício), [§ 2 Exercícios](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercícios), [§ NFR-5 Acessibilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-5-acessibilidade)

**Prerequisites:** 001-mvp/003-biblioteca-de-exercicios, 001-mvp/006-sessao-do-dia.

## Prompt

> O guitarrista escreve a tablatura do exercício dentro do próprio produto e a lê durante a prática, sem procurar em outro lugar. No editor, a tablatura é uma pauta gráfica de seis cordas dividida em compassos, com a contagem dos tempos acima. Ele escolhe o compasso — 4/4 (16 posições por compasso), 3/4 ou 6/8 (12 posições) — e a afinação do exercício: padrão (E A D G B E), drop D ou meio tom abaixo; os nomes das cordas acompanham a afinação, que vale também para o braço do mesmo exercício. Ele clica na corda e no ponto do compasso; a posição fica destacada e descrita em texto (corda, compasso, posição, casa). Digita a casa de 0 a 24 pelo teclado físico ou por um teclado numérico na tela (dois dígitos em sequência), move a seleção com as setas e apaga com Backspace ou Delete. Marca técnicas na nota — hammer-on, pull-off, slide, bend, vibrato (marcar de novo remove) — ou nota abafada ("x"). Adiciona compasso ao fim, remove o último (mínimo um) e "Limpar" apaga as notas mantendo os compassos. A pauta quebra a cada dois compassos e rola horizontalmente em telas estreitas. Não há notação rítmica nem reprodução sonora.
>
> Na sessão, a tablatura aparece em modo de leitura com compasso, afinação, contagem e técnicas. Cópias de planos (002-planos-prontos/003) levam a tablatura junto.
>
> Cenários: quando o usuário troca de 4/4 para 3/4 e notas ficariam além do último compasso, o sistema avisa antes e, ao salvar, descarta essas notas. Quando troca a afinação para drop D, os números não mudam, os nomes das cordas mudam e o sistema avisa que as notas resultantes mudaram. Quando navega só pelo teclado, cada posição anuncia corda, compasso e conteúdo.

## Scope boundary

Não inclui o braço da guitarra (003-material-do-exercicio/002 a 004).

## Open questions

- Limite máximo de compassos por tablatura (Q-4).
