# 003-material-do-exercicio / 002 — Braço: escalas, acordes e graus

**Source:** [§ FR-7 Conteúdo](../../guitar-ritual/03-functional-requirements.md#conteúdo), [§ FR-7 Graus](../../guitar-ritual/03-functional-requirements.md#graus), [§ FR-7 Região e apresentação](../../guitar-ritual/03-functional-requirements.md#região-e-apresentação), [§ FR-12 Braço e escalas na prática](../../guitar-ritual/03-functional-requirements.md#fr-12-braço-e-escalas-na-prática), [§ DM-6 Desenho do braço](../../guitar-ritual/04-data-model.md#dm-6-desenho-do-braço), [§ 2 Exercícios](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercícios), [§ NFR-5 Acessibilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-5-acessibilidade)

**Prerequisites:** 003-material-do-exercicio/001-tablatura (afinação do exercício).

## Prompt

> Quem estuda uma escala ou arpejo quer ver no braço as notas, com os graus que importam destacados, para entender o desenho em vez de decorar. No editor, o usuário escolhe o que mostrar: escala, acorde/arpejo ou escala com acorde em camadas. Escolhe a tônica entre as doze notas; em escala, uma de doze (maior, dórico, frígio, lídio, mixolídio, menor natural, lócrio, menor harmônica, menor melódica, pentatônica menor, pentatônica maior, blues); em acorde, um de dezesseis (maior, menor, diminuto, aumentado, sus2, sus4, maj7, 7, m7, m7♭5, dim7, m(maj7), 6, m6, 9, 7(9)). Em camadas, escolhe escala e tônica da escala, acorde e tônica do acorde; o acorde fica em primeiro plano e o resto da escala menor e esmaecido, com graus contados a partir da tônica do acorde. Uma grade com os doze intervalos (1, ♭2, 2... 7) permite mostrar e destacar: os intervalos da escala/acorde estão sempre mostrados; os demais entram como "extra". Tônica, terças, quintas e sétimas destacadas têm cores próprias, sempre com texto na nota e legenda. Atalhos destacam terças, quintas, sétimas ou tudo, limpam extras e adicionam a sétima que falta (menor se a terça é menor). O usuário liga/desliga cordas, escolhe o texto da nota (intervalo, nome ou nenhum) e espelha para canhotos. O braço todo (casas 0 a 17) é a região desta entrega. Uma linha de estado informa como o desenho aparece na prática e quantas notas tem; reabrir restaura a configuração completa.
>
> Na sessão, a ferramenta "Braço e escalas" (ligada por bloco no plano) mostra o desenho com as mesmas cores, textos, orientação e legenda, recortado nas casas usadas (mínimo cinco). Cópias de planos levam o desenho.
>
> Cenários: quando o usuário escolhe A pentatônica menor e destaca as terças, o ♭3 (C) aparece com cor de terça e texto "♭3". Quando desliga todas as cordas, a linha de estado diz "nenhuma nota marcada". Quando o bloco tem a ferramenta ligada mas o exercício não tem desenho, a sessão informa e leva à edição do exercício.

## Scope boundary

Não inclui faixa de casas, CAGED e notas por corda (003-material-do-exercicio/003) nem desenho manual (003-material-do-exercicio/004).
