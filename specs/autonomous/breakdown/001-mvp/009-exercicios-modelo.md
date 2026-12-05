# 001-mvp / 009 — Exercícios modelo da equipe

**Source:** [§ FR-16 Conteúdo da equipe](../../guitar-ritual/03-functional-requirements.md#fr-16-conteúdo-da-equipe), [§ FR-2 Biblioteca de exercícios](../../guitar-ritual/03-functional-requirements.md#fr-2-biblioteca-de-exercícios), [§ INT-7 Operação da equipe](../../guitar-ritual/05-integrations.md#int-7-operação-da-equipe), [§ P-5 A equipe do produto](../../guitar-ritual/01-personas-and-jobs.md#p-5-a-equipe-do-produto), [§ NFR-3 Segurança](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-segurança), [§ NFR-7 Observabilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-7-observabilidade)

**Prerequisites:** 001-mvp/003-biblioteca-de-exercicios, 001-mvp/005-plano-semanal.

## Prompt

> Quem chega ao Guitar Ritual não deveria começar com a biblioteca vazia. A equipe do produto prepara exercícios modelo — por exemplo aquecimentos cromáticos, escalas e exercícios de técnica, cada um com instruções claras do que desenvolve — e eles aparecem na biblioteca de todos os usuários, identificados como "modelo" ao lado dos marcados "seu exercício". Modelos podem ser colocados direto em blocos do plano e praticados, mas não podem ser editados nem excluídos. "Personalizar" em um modelo abre o editor com os dados dele; ao salvar, o sistema cria um exercício do usuário e o modelo permanece inalterado.
>
> A equipe não tem telas dentro do produto: carrega e atualiza os modelos por fora da interface do usuário, por uma operação restrita a pessoas autorizadas, com identidade própria separada das contas comuns. Cada carga ou atualização gera um registro permanente com quem fez, quando e sobre o quê. Atualizar um modelo não altera exercícios que usuários já personalizaram a partir dele. Os modelos guardam nome e instruções por idioma (nesta onda, só português é mostrado).
>
> Cenários: quando um usuário novo abre Exercícios, vê a lista com os modelos e um convite para criar ou personalizar. Quando ele tenta excluir um modelo, a ação não é oferecida. Quando personaliza "Cromático 1-2-3-4", muda a duração para 10 minutos e salva, passa a ter um exercício seu com 10 minutos e o modelo continua com a duração original. Quando a equipe atualiza as instruções de um modelo, usuários veem o texto novo no modelo, e as versões personalizadas não mudam.

## Scope boundary

Não inclui planos prontos da equipe nem a galeria (002-planos-prontos), nem retirada de publicações (006-galeria-comunitaria/004).

## Open questions

- Forma concreta da ferramenta da equipe e responsáveis (Q-1).
- Quantos exercícios modelo no lançamento e quem os escreve (Q-18).
