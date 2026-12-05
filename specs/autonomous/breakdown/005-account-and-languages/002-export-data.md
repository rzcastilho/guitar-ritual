# 005-conta-e-idiomas / 002 — Exportar meus dados

**Source:** [§ FR-1 Acesso e conta](../../guitar-ritual/03-functional-requirements.md#fr-1-acesso-e-conta), [§ NFR-4 Privacidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacidade), [§ NFR-8 Conformidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-8-conformidade)

**Prerequisites:** 001-mvp/002-entrada-com-google, 004-progresso/001-tela-de-progresso.

## Prompt

> O usuário obtém, sozinho e sem depender de atendimento, uma cópia dos próprios dados, como prevê a Lei Geral de Proteção de Dados. No menu de conta, a ação "Exportar meus dados" gera um arquivo legível com tudo o que o produto guarda sobre ele: dados da conta (nome, e-mail, foto, idioma), exercícios com todo o material (instruções, trechos de vídeo, links de áudio, tablatura, configuração do braço), planos com blocos e notas, registros de andamento e sessões concluídas. Gravações do gravador não entram, porque existem só no dispositivo. A tela explica o que o arquivo contém antes de gerar.
>
> Cenários: quando um usuário com 40 exercícios e 3 planos exporta os dados, recebe um arquivo com os 40 exercícios, os 3 planos com seus blocos e o histórico completo de andamentos e sessões. Quando o usuário não tem nenhum exercício próprio, o arquivo vem com a conta e listas vazias, sem erro. Quando a geração falha, a tela informa e permite tentar de novo. Quando outro usuário tenta obter a exportação de alguém, recebe recusa: cada um só exporta os próprios dados.

## Scope boundary

Não inclui importar dados de volta para o produto.

## Open questions

- Quais legislações além da brasileira se aplicam (Q-11)?
