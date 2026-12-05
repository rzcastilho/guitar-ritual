# 005-conta-e-idiomas / 003 — Excluir conta

**Source:** [§ FR-1 Acesso e conta](../../guitar-ritual/03-functional-requirements.md#fr-1-acesso-e-conta), [§ J-11 Sair e encerrar a conta](../../guitar-ritual/02-user-journeys.md#j-11-sair-e-encerrar-a-conta), [§ 4 Regras de integridade](../../guitar-ritual/04-data-model.md#4-regras-de-integridade), [§ NFR-4 Privacidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacidade), [§ 8 Galeria](../../guitar-ritual/08-edge-cases-and-error-handling.md#8-galeria)

**Prerequisites:** 001-mvp/002-entrada-com-google, 005-conta-e-idiomas/002-exportar-dados.

## Prompt

> O usuário encerra a própria conta sem depender de atendimento. No menu de conta, "Excluir conta" abre uma explicação do que será apagado — exercícios, planos, blocos, registros de andamento, sessões concluídas e publicações na galeria — e sugere exportar os dados antes. A exclusão exige confirmação explícita (por exemplo, digitar uma palavra de confirmação). Confirmada, o sistema apaga os dados e encerra a sessão de acesso, levando à tela de entrada. Planos que outros usuários já copiaram não são afetados: as cópias são independentes e permanecem com o nome do autor no momento da cópia. Gravações locais não são alcançadas pelo sistema; a tela informa que elas ficam no dispositivo até o usuário limpar os dados do navegador.
>
> Cenários: quando o usuário confirma a exclusão, volta à tela de entrada e, ao entrar de novo com a mesma conta Google, começa do zero, como um usuário novo. Quando cancela na confirmação, nada muda. Quando outro usuário tinha copiado um plano dele, a cópia continua intacta, com todos os exercícios. Quando a exclusão falha no meio, nada fica pela metade: o usuário é informado e pode tentar de novo.

## Scope boundary

Não inclui período de arrependimento ou recuperação de conta excluída — não está na especificação.
