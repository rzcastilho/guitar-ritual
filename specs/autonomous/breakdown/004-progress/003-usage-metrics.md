# 004-progresso / 003 — Métricas de uso para a equipe

**Source:** [§ 5 Métricas de sucesso](../../guitar-ritual/00-overview.md#5-métricas-de-sucesso), [§ INT-8 Medição de uso](../../guitar-ritual/05-integrations.md#int-8-medição-de-uso), [§ NFR-7 Observabilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-7-observabilidade), [§ NFR-4 Privacidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacidade), [§ 4 Componentes da parte central](../../guitar-ritual/07-architecture-overview.md#4-componentes-da-parte-central)

**Prerequisites:** 001-mvp/002-entrada-com-google, 001-mvp/006-sessao-do-dia, 001-mvp/008-metronomo-e-andamento-limpo, 002-planos-prontos/003-copiar-plano.

## Prompt

> A equipe do produto precisa saber se o Guitar Ritual está funcionando para quem estuda, sem consultar dados brutos. O produto registra eventos de uso — conta criada, sessão concluída, andamento registrado e plano copiado (plano publicado e denúncia enviada entram quando essas ações existirem) — com apenas identificador do usuário, tipo do evento e data, nunca o conteúdo de exercícios, notas ou planos. A medição é assíncrona e nunca atrasa uma ação do usuário. A partir desses eventos, a equipe acompanha quatro sinais: constância (sessões concluídas por usuário ativo por semana), evolução de andamento (variação entre primeiro e último andamento limpo por exercício, em relação ao alvo), retenção (proporção de usuários que concluem ao menos uma sessão entre o 30º e o 37º dia após o cadastro) e crescimento (contas novas por mês). O consentimento segue a política de privacidade.
>
> Cenários: quando um usuário conclui uma sessão, um evento "sessão concluída" é registrado com o identificador e a data, e a constância da semana é atualizada. Quando a medição está fora do ar, o usuário conclui a sessão normalmente, sem espera nem erro. Quando a equipe consulta a retenção, vê a proporção por coorte de cadastro sem ver nomes, e-mails ou conteúdo. Quando um usuário exclui a conta, seus eventos deixam de identificá-lo.

## Scope boundary

Não inclui metas numéricas das métricas (Q-14) nem telas de métricas para usuários.

## Open questions

- Metas numéricas de M-1 a M-4 (Q-14).
