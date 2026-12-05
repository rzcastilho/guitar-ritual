# 002-planos-prontos / 001 — Vários planos e plano ativo

**Source:** [§ FR-8 Plano de estudos — Planos](../../guitar-ritual/03-functional-requirements.md#planos), [§ DM-1 Usuário](../../guitar-ritual/04-data-model.md#dm-1-usuário), [§ DM-7 Plano](../../guitar-ritual/04-data-model.md#dm-7-plano), [§ 4 Regras de integridade](../../guitar-ritual/04-data-model.md#4-regras-de-integridade), [§ 3 Plano](../../guitar-ritual/08-edge-cases-and-error-handling.md#3-plano)

**Prerequisites:** 001-mvp/005-plano-semanal, 001-mvp/006-sessao-do-dia.

## Prompt

> O guitarrista passa a ter mais de uma rotina: por exemplo, um plano de técnica para o semestre e outro de repertório para um show, ou um plano copiado de outra pessoa guardado para depois. Ele vê a lista dos seus planos, com a indicação de qual é o ativo, e troca o plano ativo a qualquer momento; exatamente um plano é o ativo, e é ele que "Praticar" usa. Ele cria um plano novo vazio, renomeia, duplica (com todos os blocos, ferramentas e notas) e exclui planos, com confirmação. A tela Plano continua mostrando e editando a semana do plano selecionado. Um plano de um usuário é sempre dele: o ativo nunca aponta para plano de outra pessoa. O produto suporta ao menos 50 planos por usuário.
>
> Cenários: quando o usuário marca "Repertório" como ativo, "Praticar" passa a montar a sessão do dia com os blocos desse plano. Quando ele duplica "Técnica" e renomeia a cópia, os dois planos são independentes: alterar a cópia não muda o original. Quando exclui o plano ativo, fica sem plano ativo e o sistema oferece escolher outro; "Praticar" sem plano ativo leva a essa escolha. Quando exclui um plano, as sessões concluídas já gravadas continuam existindo no histórico, mesmo apontando para o plano excluído.

## Scope boundary

Não inclui começar por plano pronto ou copiar da galeria (002-planos-prontos/002 e 003) nem a indicação de plano publicado (006-galeria-comunitaria).
