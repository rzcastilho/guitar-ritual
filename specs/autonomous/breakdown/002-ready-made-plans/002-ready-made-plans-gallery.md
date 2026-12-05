# 002-planos-prontos / 002 — Galeria de planos prontos

**Source:** [§ FR-15 Galeria pública — Encontrar e copiar](../../guitar-ritual/03-functional-requirements.md#encontrar-e-copiar), [§ FR-16 Conteúdo da equipe](../../guitar-ritual/03-functional-requirements.md#fr-16-conteúdo-da-equipe), [§ J-2 Começar por um plano pronto](../../guitar-ritual/02-user-journeys.md#j-2-começar-por-um-plano-pronto), [§ P-1 A iniciante](../../guitar-ritual/01-personas-and-jobs.md#p-1-a-iniciante), [§ DM-12 Publicação](../../guitar-ritual/04-data-model.md#dm-12-publicação), [§ INT-7 Operação da equipe](../../guitar-ritual/05-integrations.md#int-7-operação-da-equipe), [§ 8 Galeria](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-galeria)

**Prerequisites:** 001-mvp/009-exercicios-modelo, 002-planos-prontos/001-varios-planos.

## Prompt

> A iniciante não sabe montar uma rotina e desiste quando a ferramenta exige configuração. Aqui ela encontra planos prontos feitos pela equipe. O menu principal ganha o destino Galeria; nesta onda a galeria mostra apenas os planos da equipe, numa área própria identificada como "da equipe". Cada plano aparece com título, autor (a equipe), nível (iniciante, intermediário, avançado), assuntos, dias de estudo por semana e minutos por semana. Ela busca por texto no título e na descrição, com resultados enquanto digita, filtra por nível e por assunto, e a lista vem da mais recente para a mais antiga. Abrir um plano mostra a semana completa, bloco a bloco, e cada exercício em modo de leitura, com instruções e trechos de vídeo — sem poder editar. A galeria só é visível para quem está conectado. Busca e filtro respondem em até 2 segundos com milhares de publicações.
>
> A equipe carrega e atualiza os planos prontos por fora das telas do produto, pela mesma operação restrita e registrada dos exercícios modelo. Atualizações não alteram cópias já feitas.
>
> Cenários: quando a iniciante filtra "iniciante", vê só planos desse nível, com "4 dias por semana · 80 min por semana". Quando a busca por "pentatônica" não encontra nada, a galeria sugere limpar os filtros. Quando a tela Plano está vazia no primeiro acesso, ela mostra dois caminhos — escolher um plano pronto na galeria ou criar um plano vazio — e o primeiro leva direto a esta área.

## Scope boundary

Não inclui copiar o plano para a conta (002-planos-prontos/003) nem planos publicados por usuários (onda 006-galeria-comunitaria).

## Open questions

- Lista de assuntos da galeria (Q-5) e se a galeria deve ordenar por popularidade (Q-6).
- Quantos planos prontos no lançamento e quem os escreve (Q-18).
