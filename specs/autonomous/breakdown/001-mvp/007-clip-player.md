# 001-mvp / 007 — Player de trechos de vídeo

**Source:** [§ FR-9 Sessão de prática — Material do exercício](../../guitar-ritual/03-functional-requirements.md#material-do-exercício), [§ FR-4 Editor de exercício: trechos de vídeo](../../guitar-ritual/03-functional-requirements.md#fr-4-editor-de-exercício-trechos-de-vídeo), [§ INT-2 Plataforma de vídeo](../../guitar-ritual/05-integrations.md#int-2-plataforma-de-vídeo), [§ NFR-9 Precisão de tempo e de áudio](../../guitar-ritual/06-non-functional-requirements.md#nfr-9-precisão-de-tempo-e-de-áudio), [§ 4 Sessão de prática](../../guitar-ritual/08-edge-cases-and-error-handling.md#4-sessão-de-prática)

**Prerequisites:** 001-mvp/004-trechos-de-video, 001-mvp/006-sessao-do-dia.

## Prompt

> Durante a prática, o guitarrista assiste exatamente ao trecho que importa, sem sair da tela. Quando o exercício do bloco tem trechos de vídeo, a sessão mostra a seção de material com um player incorporado do YouTube. O usuário escolhe o trecho; a reprodução começa no início do trecho e termina no fim. O player mostra a posição dentro do trecho e oferece tocar/pausar, voltar ao início do trecho, repetir o trecho e velocidade de 0,5×, 0,75× ou 1×. "Repetir trecho" começa como foi definido no exercício e pode ser mudado durante a prática sem alterar o exercício. Um botão abre o vídeo no YouTube já no ponto de início. O mesmo player está disponível no editor de exercício para pré-visualizar cada trecho. A reprodução começa a menos de 1 segundo do início definido e para ou repete a menos de 1 segundo do fim. O player carrega depois do restante da sessão, sem bloquear o cronômetro.
>
> Cenários: quando o trecho vai de 2:15 a 2:45 com repetir ligado, ao chegar em 2:45 o vídeo volta a 2:15. Quando o fim definido passa da duração real do vídeo, a reprodução termina no fim do vídeo e o trecho é tratado como concluído. Quando o vídeo não carrega (removido, privado, bloqueado por região), o espaço do player mostra a falha e oferece abrir na plataforma, e o resto da sessão funciona. Quando o exercício foi editado em outra aba, o material atualizado aparece ao reabrir o bloco. Quando o bloco não tem nenhum material, a seção não aparece.

## Scope boundary

Não inclui áudios de apoio nem tablatura na sessão (onda 003-material-do-exercicio).
