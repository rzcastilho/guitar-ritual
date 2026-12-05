# 007-ferramentas-de-microfone / 001 — Afinador

**Source:** [§ FR-11 Afinador](../../guitar-ritual/03-functional-requirements.md#fr-11-afinador), [§ J-10 Usar afinador e gravador pela primeira vez](../../guitar-ritual/02-user-journeys.md#j-10-usar-afinador-e-gravador-pela-primeira-vez), [§ INT-4 Microfone do dispositivo](../../guitar-ritual/05-integrations.md#int-4-microfone-do-dispositivo), [§ NFR-9 Precisão de tempo e de áudio](../../guitar-ritual/06-non-functional-requirements.md#nfr-9-precisão-de-tempo-e-de-áudio), [§ 6 Microfone, afinador e gravador](../../guitar-ritual/08-edge-cases-and-error-handling.md#6-microfone-afinador-e-gravador)

**Prerequisites:** 001-mvp/006-sessao-do-dia, 003-material-do-exercicio/001-tablatura (afinação do exercício).

## Prompt

> O guitarrista pega a guitarra e afina sem sair da tela da sessão. No plano, o bloco passa a poder ligar a ferramenta "Afinador". Na primeira vez, antes de pedir o microfone, o sistema explica para que ele serve e que o áudio é analisado no próprio dispositivo, sem ser guardado nem enviado. Com o microfone liberado, o afinador mostra a nota detectada, a frequência e o desvio em relação à nota mais próxima, com um ponteiro que fica no centro quando afinado, e indica "afinado" também em texto. O usuário pode escolher a corda que está afinando; o afinador passa a comparar com a nota dessa corda, seguindo a afinação do exercício do bloco (padrão, drop D ou meio tom abaixo). Detecta as seis cordas nas três afinações, com resolução de 1 centésimo de semitom e erro menor que 3, e reage a uma corda tocada em menos de 200 ms.
>
> Cenários: quando o exercício é em drop D e o usuário escolhe a sexta corda, a referência é D, não E. Quando a permissão é negada ou não há microfone, o afinador mostra o motivo e como liberar, e cronômetro, metrônomo e material continuam funcionando. Quando há ruído ou som sem altura definida, não mostra nota e orienta a tocar uma corda de cada vez. Quando o metrônomo ou vídeo está tocando, avisa que o som ambiente pode atrapalhar. Quando o microfone é desconectado, volta ao estado de espera.

## Scope boundary

Não inclui afinações personalizadas nem instrumentos de sete ou oito cordas — fora do escopo.
