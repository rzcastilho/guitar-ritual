# 003-material-do-exercicio / 005 — Áudios de apoio por link

**Source:** [§ FR-5 Editor de exercício: áudios](../../guitar-ritual/03-functional-requirements.md#fr-5-editor-de-exercício-áudios), [§ FR-9 Sessão de prática — Material do exercício](../../guitar-ritual/03-functional-requirements.md#material-do-exercício), [§ INT-3 Áudios externos](../../guitar-ritual/05-integrations.md#int-3-áudios-externos), [§ DM-4 Áudio](../../guitar-ritual/04-data-model.md#dm-4-áudio), [§ 2 Exercícios](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercícios), [§ 6 Fronteiras de confiança](../../guitar-ritual/07-architecture-overview.md#6-fronteiras-de-confiança)

**Prerequisites:** 001-mvp/003-biblioteca-de-exercicios, 001-mvp/008-metronomo-e-andamento-limpo.

## Prompt

> O guitarrista toca sobre uma backing track ou compara com uma gravação de referência sem sair da sessão. No editor, ele adiciona um áudio informando o link de um arquivo externo e, opcionalmente, início, fim (minutos:segundos) e nome. O produto não recebe nem armazena arquivos de áudio: guarda só o endereço, intervalo, nome e tipo. Sem início e fim, vale o áudio inteiro; só com início, vale dali em diante. Cada áudio tem tipo "Backing track" ou "Referência", alternável na lista, e aparece com nome, origem (o domínio do link) e intervalo; áudio sem nome recebe o domínio como nome. O resumo do exercício conta os áudios. Endereços só são aceitos com protocolo seguro e são sempre exibidos como texto, nunca executados.
>
> Na sessão, os áudios aparecem com nome, tipo e intervalo. Quando o link aponta direto para um arquivo que o navegador toca, o áudio toca em player incorporado respeitando início e fim; senão, abre em outra aba. A opção de silenciar o metrônomo durante a mídia passa a valer também para áudios. Cópias de planos levam os links de áudio.
>
> Cenários: quando o usuário informa "www.site.com/track.mp3" sem protocolo, ou com protocolo inseguro, o editor recusa com "informe um link completo e seguro". Quando informa início 1:30 e fim 0:45, recusa porque o fim não vem depois do início. Quando o link é uma página e não um arquivo, ou o servidor de origem não permite tocar em outro site, a sessão mostra "não foi possível tocar aqui" e um botão para abrir em outra aba. Quando o link deixa de existir, o mesmo aviso aparece.

## Scope boundary

Não inclui envio de arquivos de áudio pelo usuário — fora do escopo do produto.

## Open questions

- O produto deve verificar links de áudio e vídeo ao serem informados e periodicamente (Q-10)?
