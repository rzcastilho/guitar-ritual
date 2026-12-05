# 004-progresso / 001 — Tela de progresso da semana

**Source:** [§ FR-14 Registro de andamento e progresso](../../guitar-ritual/03-functional-requirements.md#fr-14-registro-de-andamento-e-progresso), [§ J-6 Acompanhar o progresso](../../guitar-ritual/02-user-journeys.md#j-6-acompanhar-o-progresso), [§ DM-10 Sessão concluída](../../guitar-ritual/04-data-model.md#dm-10-sessão-concluída), [§ DM-11 Registro de andamento](../../guitar-ritual/04-data-model.md#dm-11-registro-de-andamento), [§ 7 Progresso](../../guitar-ritual/08-edge-cases-and-error-handling.md#7-progresso)

**Prerequisites:** 001-mvp/006-sessao-do-dia, 001-mvp/008-metronomo-e-andamento-limpo, 002-planos-prontos/001-varios-planos.

## Prompt

> No fim da semana, o guitarrista quer ver quanto estudou e o que evoluiu, para manter a motivação e ajustar o plano. O menu principal ganha o destino Progresso. A tela mostra três números da semana atual (segunda a domingo, no fuso do usuário): minutos em sessões concluídas, sessões concluídas e andamentos registrados. Abaixo, os minutos por dia da semana, com o dia atual destacado e o valor exato de cada dia disponível ao apontar ou focar (não só visualmente). Para cada exercício com registro, a tela mostra o último andamento limpo, o alvo, o primeiro andamento, o número de registros, quanto falta para o alvo e uma barra que representa o caminho do primeiro registro ao alvo; alvo atingido aparece em texto. O alvo usado é o do bloco mais recente do exercício no plano ativo; sem bloco, o alvo padrão do exercício. O resumo de fim de sessão ganha um caminho para esta tela.
>
> Cenários: quando o exercício foi de 80 a 104 bpm com alvo 120, a linha mostra "104 · alvo 120 · faltam 16" e a barra cobre 24 de 40 do caminho. Quando o último registro passa do alvo, a barra fica cheia com "alvo atingido". Quando o último é menor que o primeiro, a barra fica vazia e os números mostram a queda sem julgamento. Quando há um único registro, mostra o valor, o alvo e "1 registro". Quando o exercício foi excluído, aparece com o nome que tinha, identificado como excluído. Sem nenhuma sessão nem registro, a tela explica como os dados aparecem e leva à prática.

## Scope boundary

Não inclui semanas anteriores (004-progresso/002) nem dias seguidos de estudo (Q-16).

## Open questions

- Mostrar dias seguidos de estudo (Q-16)?
- Como contam sessões de outro dia praticadas hoje (Q-17)?
