# 001-mvp / 004 — Trechos de vídeo no exercício

**Source:** [§ FR-4 Editor de exercício: trechos de vídeo](../../guitar-ritual/03-functional-requirements.md#fr-4-editor-de-exercício-trechos-de-vídeo), [§ INT-2 Plataforma de vídeo](../../guitar-ritual/05-integrations.md#int-2-plataforma-de-vídeo), [§ DM-3 Trecho de vídeo](../../guitar-ritual/04-data-model.md#dm-3-trecho-de-vídeo), [§ 2 Exercícios](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercícios)

**Prerequisites:** 001-mvp/003-biblioteca-de-exercicios.

## Prompt

> Quem estuda por vídeo-aula perde tempo procurando o ponto certo do vídeo a cada exercício. Aqui o guitarrista guarda dentro do exercício o intervalo exato que interessa. No editor, ele cola o link de um vídeo do YouTube, informa início e fim em minutos e segundos (por exemplo 2:15; início vazio vale zero) e, se quiser, um nome para o trecho; trecho sem nome recebe um nome padrão numerado ("Trecho 1", "Trecho 2"). Um exercício pode ter vários trechos, do mesmo vídeo ou de vídeos diferentes. Cada trecho aparece na lista com miniatura do vídeo, nome, intervalo e duração, e tem a opção "Repetir trecho", que define se a reprodução volta ao início ao chegar ao fim. O usuário remove trechos da lista. O resumo do exercício e a biblioteca passam a contar os vídeos.
>
> O produto guarda apenas o identificador do vídeo, início, fim, nome e a opção de repetir; nunca guarda nem redistribui o vídeo. A restrição de plataforma é fixa: os vídeos são do YouTube, reproduzidos em player incorporado conforme os termos da plataforma.
>
> Cenários: quando o link não é reconhecido como vídeo do YouTube, o formulário mostra "link não reconhecido" e não adiciona. Quando o tempo é "2:7x", mostra que o formato esperado é minutos:segundos. Quando o fim (1:00) não vem depois do início (1:30), recusa com mensagem específica. Quando o link é válido mas o vídeo é privado, removido ou com incorporação bloqueada, o trecho é aceito e aparece marcado como indisponível, com opção de abrir na plataforma e de remover.

## Scope boundary

Não inclui reproduzir o trecho (pré-visualização no editor e player da sessão ficam em 001-mvp/007-player-de-trechos).
