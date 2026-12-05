# 004-progresso / 002 — Semanas anteriores

**Source:** [§ FR-14 Registro de andamento e progresso](../../guitar-ritual/03-functional-requirements.md#fr-14-registro-de-andamento-e-progresso), [§ 2 Premissas](../../guitar-ritual/09-assumptions-and-open-questions.md#2-premissas), [§ NFR-2 Escala e disponibilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-2-escala-e-disponibilidade)

**Prerequisites:** 004-progresso/001-tela-de-progresso.

## Prompt

> O guitarrista que estuda há meses quer comparar a semana atual com as anteriores e ver se a constância se mantém. Na tela Progresso, ele navega para a semana anterior e para a seguinte (até a atual) e vê os mesmos números daquela semana: minutos em sessões concluídas, sessões concluídas, andamentos registrados e minutos por dia, de segunda a domingo. A tela indica claramente qual semana está mostrando (por exemplo "24 a 30 de novembro"), com datas no formato do idioma do usuário. A evolução por exercício continua mostrando o histórico completo (primeiro e último registro de todos os tempos). O produto mantém ao menos cinco anos de histórico de andamento por usuário e a tela continua utilizável em até 2 segundos.
>
> Cenários: quando o usuário volta uma semana, vê os minutos de cada dia daquela semana e nenhum dia aparece destacado como hoje. Quando chega à semana atual, o botão de avançar fica indisponível. Quando uma semana passada não tem nenhuma sessão, os números aparecem zerados com uma mensagem neutra, sem levar à prática. Quando volta a uma semana anterior ao cadastro, a navegação para nela.

## Scope boundary

Não inclui gráficos de longo prazo nem comparação entre exercícios — não estão na especificação.
