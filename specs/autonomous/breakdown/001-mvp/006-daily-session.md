# 001-mvp / 006 — Sessão de prática do dia

**Source:** [§ FR-9 Sessão de prática — Estrutura](../../guitar-ritual/03-functional-requirements.md#estrutura), [§ Cronômetro](../../guitar-ritual/03-functional-requirements.md#cronômetro), [§ Encerramento](../../guitar-ritual/03-functional-requirements.md#encerramento), [§ J-5 Praticar a sessão do dia](../../guitar-ritual/02-user-journeys.md#j-5-praticar-a-sessão-do-dia), [§ DM-9 Estado da sessão do dia](../../guitar-ritual/04-data-model.md#dm-9-estado-da-sessão-do-dia), [§ DM-10 Sessão concluída](../../guitar-ritual/04-data-model.md#dm-10-sessão-concluída), [§ 4 Sessão de prática](../../guitar-ritual/08-edge-cases-and-error-handling.md#4-sessão-de-prática), [§ 5 Conexão](../../guitar-ritual/08-edge-cases-and-error-handling.md#5-conexão), [§ NFR-9 Precisão de tempo e de áudio](../../guitar-ritual/06-non-functional-requirements.md#nfr-9-precisão-de-tempo-e-de-áudio)

**Prerequisites:** 001-mvp/005-plano-semanal.

## Prompt

> Ao sentar para estudar, o guitarrista não decide nada: "Praticar" monta a sessão com os blocos do dia atual do plano ativo, na ordem do plano. O cabeçalho mostra o dia, o número de blocos, o total de minutos e uma barra de progresso (minutos concluídos sobre o total). A lista mostra cada bloco com nome, categoria, duração e estado — pendente, em andamento ou concluído, sempre em texto além de cor — e o usuário pode selecionar qualquer um. O bloco em foco mostra categoria, duração, nome, instruções do exercício e as notas do bloco.
>
> Cada bloco tem um cronômetro regressivo que começa na duração do bloco; o usuário inicia e pausa, e trocar de bloco pausa e preserva o tempo restante. "Reiniciar cronômetro" volta à duração e desmarca a conclusão. Ao chegar a zero, o sistema emite um sinal sonoro e mostra uma mensagem (anunciada a leitores de tela) oferecendo concluir ou reiniciar. "Concluir bloco" leva ao próximo pendente; dá para concluir antes do tempo ou pular. Concluído o último pendente, aparece o resumo (blocos e minutos, com caminhos para o Plano) e a sessão é gravada com data, minutos e número de blocos. O cronômetro não atrasa com a aba em segundo plano ou a tela bloqueada. A sessão fica utilizável em até 2 segundos.
>
> Cenários: quando hoje é dia de descanso, a sessão informa e oferece praticar os blocos de outro dia da semana. Quando o usuário sai no meio e volta no mesmo dia, continua de onde parou; no dia seguinte, a sessão recomeça do zero, e uma sessão que atravessa a meia-noite é gravada no dia em que começou. Quando a conexão cai, cronômetro e instruções continuam e as conclusões ficam em fila, marcadas como pendentes, até a conexão voltar. Quando o plano muda durante a sessão, ao reabri-la blocos novos entram como pendentes e removidos saem. Quando todos os blocos já estão concluídos ao abrir, a sessão abre no resumo e permite reiniciar blocos; quando o bloco não tem ferramenta ligada, o painel de ferramentas informa e indica onde ligar no plano.

## Scope boundary

Não inclui player de vídeo, metrônomo nem registro de andamento (001-mvp/007 e 008), nem outras ferramentas (ondas 003 e 007).

## Open questions

- Praticar blocos de outro dia conta como sessão do dia praticado? Pode haver mais de uma sessão concluída por dia (Q-17)?
