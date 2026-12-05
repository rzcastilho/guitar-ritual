# 006-galeria-comunitaria / 002 — Atualizar e retirar publicação

**Source:** [§ FR-15 Galeria pública — Publicar](../../guitar-ritual/03-functional-requirements.md#publicar), [§ FR-8 Plano de estudos — Planos](../../guitar-ritual/03-functional-requirements.md#planos), [§ 3 Ciclos de vida](../../guitar-ritual/04-data-model.md#3-ciclos-de-vida), [§ 3 Plano](../../guitar-ritual/08-edge-cases-and-error-handling.md#3-plano), [§ 8 Galeria](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-galeria)

**Prerequisites:** 006-galeria-comunitaria/001-publicar-plano.

## Prompt

> Depois de publicar, o autor continua dono do que compartilhou: pode levar as melhorias do plano para a galeria ou tirá-lo do ar. A lista de planos passa a indicar quais estão publicados. Quando o autor edita um plano publicado, a galeria continua mostrando o retrato publicado, e o plano indica que há alterações não publicadas. "Atualizar publicação" substitui o retrato pelo estado atual do plano, mostrando de novo o que se torna público antes de confirmar. "Retirar da galeria" tira a publicação do ar a qualquer momento; o autor pode publicar de novo depois. Retirar ou atualizar não afeta cópias já feitas por outros usuários. A publicação passa pelos estados publicada, retirada pelo autor e retirada pela equipe.
>
> Cenários: quando o autor adiciona um bloco ao plano publicado, a galeria ainda mostra a versão anterior e o plano exibe "alterações não publicadas"; ao atualizar, a galeria passa a mostrar o novo bloco. Quando o autor retira a publicação, ela some da galeria imediatamente e o plano deixa de aparecer como publicado. Quando outro usuário estava vendo a publicação retirada e tenta copiar, é informado de que o plano não está mais disponível. Quando o autor exclui um plano publicado, a confirmação informa que a publicação também será retirada.

## Scope boundary

Não inclui retirada pela equipe (006-galeria-comunitaria/004) nem aviso a quem copiou (Q-7).
