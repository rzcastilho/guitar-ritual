# 006-galeria-comunitaria / 003 — Denunciar publicação

**Source:** [§ FR-17 Denúncias](../../guitar-ritual/03-functional-requirements.md#fr-17-denúncias), [§ J-9 Denunciar um plano](../../guitar-ritual/02-user-journeys.md#j-9-denunciar-um-plano), [§ INT-6 Canal de denúncias](../../guitar-ritual/05-integrations.md#int-6-canal-de-denúncias), [§ DM-13 Denúncia](../../guitar-ritual/04-data-model.md#dm-13-denúncia), [§ NFR-2 Escala e disponibilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-2-escala-e-disponibilidade), [§ NFR-4 Privacidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacidade), [§ 8 Galeria](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-galeria)

**Prerequisites:** 006-galeria-comunitaria/001-publicar-plano.

## Prompt

> A galeria distribui links de terceiros sem análise prévia, então qualquer usuário precisa poder avisar a equipe sobre um plano impróprio. Toda publicação de usuário tem a ação "Denunciar". O denunciante escolhe um motivo — conteúdo impróprio, violação de direito autoral, link quebrado ou malicioso, ou outro — e pode escrever um comentário. O sistema confirma o recebimento e encaminha a denúncia à equipe por um canal externo, com título e endereço da publicação, autor, motivo, comentário, denunciante e data. Nenhuma denúncia se perde: se o encaminhamento falha, a denúncia fica guardada e é reenviada até a confirmação, e a equipe é alertada quando pendências se acumulam. A identidade do denunciante é conhecida pela equipe e nunca mostrada ao autor. A publicação denunciada continua visível até a decisão da equipe. O produto limita a frequência de denúncias por usuário.
>
> Cenários: quando o usuário denuncia um plano por "link quebrado ou malicioso", vê a confirmação e a ação passa a indicar "denúncia enviada"; ele não consegue denunciar a mesma publicação de novo. Quando o canal da equipe está fora do ar, o denunciante recebe a confirmação normalmente e o envio é refeito automaticamente. Quando o usuário vê o próprio plano na galeria, a ação "Denunciar" não é oferecida. Quando a publicação é um plano da equipe, a ação também não aparece.

## Scope boundary

Não inclui o tratamento da denúncia pela equipe (006-galeria-comunitaria/004) nem ocultação automática após várias denúncias (Q-13).

## Open questions

- Forma concreta do canal, responsáveis e prazo de resposta (Q-1) — maior risco do escopo.
- Ocultar automaticamente após N denúncias (Q-13)?
