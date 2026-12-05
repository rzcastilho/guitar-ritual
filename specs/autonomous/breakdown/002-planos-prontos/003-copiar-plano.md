# 002-planos-prontos / 003 — Copiar plano para minha conta

**Source:** [§ FR-15 Galeria pública — Encontrar e copiar](../../guitar-ritual/03-functional-requirements.md#encontrar-e-copiar), [§ J-2 Começar por um plano pronto](../../guitar-ritual/02-user-journeys.md#j-2-começar-por-um-plano-pronto), [§ J-8 Encontrar e copiar um plano de outra pessoa](../../guitar-ritual/02-user-journeys.md#j-8-encontrar-e-copiar-um-plano-de-outra-pessoa), [§ 4 Regras de integridade](../../guitar-ritual/04-data-model.md#4-regras-de-integridade), [§ 5 Padrões de comunicação](../../guitar-ritual/07-architecture-overview.md#5-padrões-de-comunicação), [§ 8 Galeria](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-galeria), [§ NFR-3 Segurança](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-segurança)

**Prerequisites:** 002-planos-prontos/002-galeria-de-planos-prontos.

## Prompt

> A iniciante escolhe um plano pronto e pratica no mesmo dia. Na página do plano, "Copiar para minha conta" cria na conta dela um plano novo e uma cópia de cada exercício usado, com todo o material que o exercício tiver, e os blocos com suas durações, andamentos e ferramentas. A cópia é uma operação única, tudo ou nada: um plano copiado pela metade seria inutilizável. A cópia é independente — mudanças ou retirada do original não a afetam, e mudanças na cópia não afetam o original — e registra de qual publicação e de qual autor veio, mostrando essa origem à dona da cópia. Depois de copiar, o sistema pergunta se o plano copiado passa a ser o ativo; se ela recusar, ele fica guardado na lista de planos, inativo. Se ela aceitar, segue para "Praticar hoje". O produto limita a frequência de cópias por usuário para evitar abuso.
>
> Cenários: quando ela já tem um exercício chamado "Cromático 1-2-3-4" e copia um plano que usa um exercício com o mesmo nome, os dois são mantidos e o copiado recebe uma marca no nome que identifica a origem. Quando a cópia falha no meio, nada é criado na conta e ela pode tentar de novo. Quando ela tenta copiar o mesmo plano pela segunda vez, o sistema avisa que já existe uma cópia e pergunta se quer outra. Quando o plano foi retirado da galeria enquanto ela o visualizava, ao copiar o sistema informa que não está mais disponível.

## Scope boundary

Não inclui aviso de atualizações do original nem sincronização com ele (Q-7, fora desta especificação).

## Open questions

- Quem copiou deve ser avisado de atualizações do original (Q-7)?
