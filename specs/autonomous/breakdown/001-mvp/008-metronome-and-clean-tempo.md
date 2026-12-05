# 001-mvp / 008 — Metrônomo e andamento limpo

**Source:** [§ FR-10 Metrônomo](../../guitar-ritual/03-functional-requirements.md#fr-10-metrônomo), [§ FR-14 Registro de andamento e progresso](../../guitar-ritual/03-functional-requirements.md#fr-14-registro-de-andamento-e-progresso), [§ FR-9 Sessão de prática — Material do exercício](../../guitar-ritual/03-functional-requirements.md#material-do-exercício), [§ DM-11 Registro de andamento](../../guitar-ritual/04-data-model.md#dm-11-registro-de-andamento), [§ NFR-9 Precisão de tempo e de áudio](../../guitar-ritual/06-non-functional-requirements.md#nfr-9-precisão-de-tempo-e-de-áudio), [§ 4 Sessão de prática](../../guitar-ritual/08-edge-cases-and-error-handling.md#4-sessão-de-prática)

**Prerequisites:** 001-mvp/006-sessao-do-dia, 001-mvp/007-player-de-trechos.

## Prompt

> O guitarrista sobe o andamento com método: pratica com metrônomo e, quando toca limpo, registra esse andamento para começar dali na próxima vez. Nos blocos com o metrônomo ligado no plano, a sessão mostra o andamento atual, ajustável em passos de 1 e de 5 entre 40 e 240, um botão de tap para definir o andamento tocando no ritmo, e o compasso (2/4, 3/4, 4/4 ou 6/8). Ligado, emite um clique por tempo, com som distinto no primeiro tempo, e acende um indicador visual junto com cada clique. É independente do cronômetro. O intervalo entre cliques não varia mais de 5 ms, mesmo com a aba em segundo plano ou vídeo tocando, e não acumula atraso: após 10 minutos, o desvio total é menor que um clique. O usuário pode optar por silenciar o metrônomo automaticamente enquanto um vídeo toca.
>
> Em cada bloco, o usuário registra o andamento atual como "andamento limpo"; o registro guarda exercício, andamento, data e hora e pertence ao exercício, não ao bloco — blocos diferentes do mesmo exercício compartilham o histórico. O bloco lista os registros anteriores, do mais antigo ao mais recente, com data, e o usuário apaga um registro feito por engano. O resumo da sessão passa a incluir os andamentos registrados no dia. O histórico de um exercício excluído é mantido com o nome que ele tinha.
>
> Cenários: quando o bloco abre e o exercício tem último registro de 92 bpm, o metrônomo começa em 92 e a tela diz que veio do último andamento limpo e mostra o alvo; sem registro, começa no andamento inicial do bloco. Quando o usuário troca de bloco com o metrônomo ligado, ele continua no andamento do novo bloco. Quando o navegador bloqueia som, o primeiro toque em ligar libera o áudio. Quando a sessão está aberta em duas abas, registros não se duplicam nem se perdem.

## Scope boundary

Não inclui a tela Progresso com a evolução por exercício (onda 004-progresso).

## Open questions

- Os limites de precisão (5 ms, um clique em 10 min) precisam ser confirmados como critério de aceite (Q-15).
