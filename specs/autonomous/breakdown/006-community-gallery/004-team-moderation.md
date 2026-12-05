# 006-galeria-comunitaria / 004 — Moderação pela equipe

**Source:** [§ FR-17 Denúncias](../../guitar-ritual/03-functional-requirements.md#fr-17-denúncias), [§ INT-7 Operação da equipe](../../guitar-ritual/05-integrations.md#int-7-operação-da-equipe), [§ P-5 A equipe do produto](../../guitar-ritual/01-personas-and-jobs.md#p-5-a-equipe-do-produto), [§ 3 Ciclos de vida](../../guitar-ritual/04-data-model.md#3-ciclos-de-vida), [§ NFR-3 Segurança](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-segurança), [§ NFR-7 Observabilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-7-observabilidade), [§ NFR-8 Conformidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-8-conformidade)

**Prerequisites:** 001-mvp/009-exercicios-modelo (operação da equipe), 006-galeria-comunitaria/003-denunciar-publicacao.

## Prompt

> A equipe precisa tirar do ar, rápido, o que for impróprio na galeria — sem telas dentro do produto. Pela mesma operação restrita usada para carregar conteúdo modelo (identidade própria, autorização explícita, separada das contas comuns), a equipe consulta as denúncias de uma publicação, retira uma publicação da galeria e restaura uma retirada feita por engano. A retirada vale imediatamente: a publicação some da galeria para todos. Toda operação gera um registro permanente com quem fez, quando e sobre qual publicação. O autor de uma publicação retirada pela equipe vê, junto ao plano, que a publicação foi retirada pela equipe, e não consegue republicá-la sem antes alterar o plano. Cópias já feitas por outros usuários não são afetadas. A mesma operação atende pedidos de retirada feitos por titulares de direitos, recebidos por procedimento fora do produto.
>
> Cenários: quando a equipe retira uma publicação denunciada por direito autoral, ela some da galeria na hora e o registro de operação mostra quem retirou e quando. Quando o autor abre o plano, vê "publicação retirada pela equipe" e a ação de publicar fica indisponível até ele alterar algum bloco. Quando a equipe restaura uma publicação retirada por engano, ela volta à galeria como estava. Quando alguém sem autorização tenta executar uma operação da equipe, recebe recusa e a tentativa fica registrada.

## Scope boundary

Não inclui telas de administração ou papel de moderador dentro do produto — fora do escopo da primeira versão.

## Open questions

- Ferramenta, responsáveis e prazo de resposta (Q-1).
