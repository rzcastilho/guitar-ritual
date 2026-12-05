# 007-ferramentas-de-microfone / 002 — Gravador de trechos

**Source:** [§ FR-13 Gravador](../../guitar-ritual/03-functional-requirements.md#fr-13-gravador), [§ J-10 Usar afinador e gravador pela primeira vez](../../guitar-ritual/02-user-journeys.md#j-10-usar-afinador-e-gravador-pela-primeira-vez), [§ INT-4 Microfone do dispositivo](../../guitar-ritual/05-integrations.md#int-4-microfone-do-dispositivo), [§ INT-5 Armazenamento no dispositivo](../../guitar-ritual/05-integrations.md#int-5-armazenamento-no-dispositivo), [§ DM-14 Gravação](../../guitar-ritual/04-data-model.md#dm-14-gravação), [§ 6 Microfone, afinador e gravador](../../guitar-ritual/08-edge-cases-and-error-handling.md#6-microfone-afinador-e-gravador)

**Prerequisites:** 007-ferramentas-de-microfone/001-afinador (fluxo de permissão do microfone).

## Prompt

> Enquanto toca, o guitarrista não percebe todos os erros; gravar e ouvir resolve isso. No plano, o bloco passa a poder ligar a ferramenta "Gravador". Com o microfone liberado (mesma explicação prévia do afinador), o usuário inicia e encerra uma gravação; durante a gravação, a tela indica que está gravando e mostra o tempo decorrido. Encerrada, ele ouve na própria tela e decide manter ou descartar. Gravações mantidas ficam associadas ao exercício, com data e hora, e podem ser ouvidas e apagadas em sessões futuras neste mesmo dispositivo. As gravações ficam apenas no dispositivo: o sistema não as recebe, não as publica, não as exporta e não as inclui em cópias de planos. A tela informa que elas existem só neste dispositivo e podem ser perdidas se os dados do navegador forem apagados. Cada gravação tem duração máxima.
>
> Cenários: quando a gravação atinge a duração máxima, é encerrada com aviso e fica disponível para ouvir. Quando o microfone é desconectado no meio, a gravação termina e o trecho gravado até ali é oferecido ao usuário. Quando o espaço do dispositivo acaba, o gravador informa e pede que o usuário apague gravações. Quando o usuário abre o mesmo exercício em outro dispositivo, as gravações não aparecem e a tela explica por quê. Quando a permissão é negada, o gravador mostra o motivo e como resolver, e a sessão segue normal.

## Scope boundary

Não inclui sincronizar gravações entre dispositivos (Q-8).

## Open questions

- Duração máxima de cada gravação e se no futuro acompanham o usuário entre dispositivos (Q-8, A-12).
