# Casos de borda e tratamento de erros

Organizado por área. Cada item descreve a situação e o comportamento esperado.

## Princípios

1. **A prática nunca trava.** Uma falha de vídeo, áudio, microfone ou conexão não impede cronômetro e metrônomo de funcionar.
2. **Mensagens dizem o que aconteceu e o que fazer.** Sem códigos de erro, sem culpar o usuário.
3. **Nada se perde em silêncio.** O que o usuário fez e ainda não foi gravado fica visível como pendente.

## 1. Acesso

| ID | Situação | Comportamento |
|---|---|---|
| EC-1.1 | Janela do provedor fechada pelo usuário. | Aviso de login cancelado; botão para tentar de novo (FR-1.7). |
| EC-1.2 | Provedor fora do ar ou acesso recusado. | Aviso de falha com orientação (FR-1.8). |
| EC-1.3 | O navegador bloqueia a janela do provedor. | A tela explica que a janela foi bloqueada e como permitir. |
| EC-1.4 | A sessão de acesso expira durante o uso. | O sistema leva à tela de entrada com o aviso de área restrita; depois de entrar, o usuário volta à tela em que estava. Alterações pendentes no dispositivo são enviadas após a nova entrada. |
| EC-1.5 | A sessão de acesso expira durante uma sessão de prática. | Cronômetro e metrônomo continuam. O aviso para entrar de novo aparece sem interromper; os registros ficam pendentes até a nova entrada. |
| EC-1.6 | O usuário muda o nome ou a foto no provedor. | O produto atualiza na próxima entrada (FR-1.5). Publicações passam a mostrar o nome novo. |
| EC-1.7 | O usuário perde o acesso à conta no provedor. | Não há outro meio de entrar. A recuperação é pelo provedor. Ver Q-3. |

## 2. Exercícios

| ID | Situação | Comportamento |
|---|---|---|
| EC-2.1 | Biblioteca sem exercícios próprios. | A lista mostra os modelos e convida a criar ou personalizar. |
| EC-2.2 | Link de vídeo válido no formato, mas de vídeo inexistente, privado ou com incorporação bloqueada. | O trecho é aceito; na lista e na prática, aparece como indisponível, com a opção de abrir na plataforma e de remover. |
| EC-2.3 | Fim do trecho além da duração real do vídeo. | A reprodução termina no fim do vídeo; o trecho é tratado como concluído. |
| EC-2.4 | Link de áudio que não toca dentro do produto. | Mensagem "não foi possível tocar aqui" e botão para abrir em outra aba (FR-5.6). |
| EC-2.5 | Link de áudio que deixa de existir. | Mesmo comportamento de EC-2.4. |
| EC-2.6 | Tablatura com centenas de compassos. | A pauta continua utilizável; há um limite máximo de compassos por exercício (Q-4). |
| EC-2.7 | Braço sem nenhuma nota (todas as cordas desligadas, faixa de casas sem notas da escala). | O editor mostra o braço vazio e a linha de estado informa "nenhuma nota marcada". Na prática, vale FR-12.3. |
| EC-2.8 | Troca de afinação com tablatura e braço já preenchidos. | Os números da tablatura não mudam; os nomes das cordas mudam. O braço automático é recalculado. Marcas do braço manual ficam nas mesmas casas. O sistema avisa que as notas resultantes mudaram. |
| EC-2.9 | Edição do mesmo exercício em duas abas ou dois dispositivos. | A última gravação prevalece; a aba desatualizada é avisada ao tentar salvar e pode recarregar ou sobrescrever. |
| EC-2.10 | Falha ao salvar. | O editor mantém tudo o que foi digitado, informa a falha e permite tentar de novo. |

## 3. Plano

| ID | Situação | Comportamento |
|---|---|---|
| EC-3.1 | Nenhum plano. | Estado vazio com dois caminhos (FR-8.2). |
| EC-3.2 | Plano com todos os dias vazios. | A semana mostra sete dias de descanso; "Praticar hoje" leva ao aviso de FR-9.3. |
| EC-3.3 | Mover para o dia anterior a partir de segunda, ou para o seguinte a partir de domingo. | A ação fica indisponível nesses casos. |
| EC-3.4 | Mover para cima o primeiro bloco ou para baixo o último. | A ação fica indisponível. |
| EC-3.5 | Dia com total acima de um limite alto (por exemplo, mais de 4 horas). | O sistema não impede, mas destaca o total do dia. |
| EC-3.6 | Exclusão do plano ativo. | O usuário fica sem plano ativo; o sistema oferece escolher outro. |
| EC-3.7 | Exclusão de um plano publicado. | A confirmação informa que a publicação também será retirada. |
| EC-3.8 | Falha ao gravar uma alteração. | A alteração permanece na tela, marcada como não gravada, e é reenviada. Se o usuário tenta sair, é avisado. |

## 4. Sessão de prática

| ID | Situação | Comportamento |
|---|---|---|
| EC-4.1 | Dia de descanso. | Aviso e oferta de praticar outro dia (FR-9.3). |
| EC-4.2 | Todos os blocos já concluídos ao abrir. | A sessão abre no resumo; o usuário pode reiniciar blocos. |
| EC-4.3 | Bloco sem nenhuma ferramenta ligada. | O painel de ferramentas informa isso e indica onde ligar. |
| EC-4.4 | Bloco sem material. | A seção de material não aparece (FR-9.10). |
| EC-4.5 | Vídeo não carrega. | O espaço do player mostra a falha e a opção de abrir na plataforma. O restante da tela funciona. |
| EC-4.6 | Metrônomo ligado e vídeo tocando. | Os dois soam, salvo se o usuário optou por silenciar o metrônomo durante a mídia (FR-9.17). |
| EC-4.7 | O usuário troca de bloco com o metrônomo ligado. | O metrônomo continua e passa ao andamento do novo bloco (FR-10.2). |
| EC-4.8 | Aba em segundo plano ou tela bloqueada. | Cronômetro e metrônomo mantêm o tempo correto (NFR-9.1, NFR-9.3). O aviso sonoro de tempo esgotado toca mesmo com a aba em segundo plano. |
| EC-4.9 | Virada do dia durante a sessão. | A sessão em andamento continua sendo a do dia em que começou e é gravada nesse dia. |
| EC-4.10 | Sessão aberta em duas abas. | O estado mais recente prevalece ao reabrir. Registros de andamento não se duplicam nem se perdem. |
| EC-4.11 | O navegador bloqueia som antes de uma ação do usuário. | O primeiro toque em iniciar ou ligar libera o som; se o aviso de tempo esgotado não puder tocar, a mensagem visual aparece do mesmo jeito. |
| EC-4.12 | O exercício do bloco foi editado em outra aba durante a sessão. | O material atualizado aparece ao reabrir o bloco. |

## 5. Conexão

| ID | Situação | Comportamento |
|---|---|---|
| EC-5.1 | Conexão cai durante a sessão de prática. | Cronômetro, metrônomo, afinador, gravador, tablatura e braço continuam. Vídeo e áudio externos param. Conclusões de bloco e registros de andamento ficam em fila no dispositivo, marcados como pendentes, e são enviados quando a conexão volta. |
| EC-5.2 | Conexão cai fora da sessão. | A tela informa que está sem conexão; o que já está carregado continua legível; alterações ficam pendentes. |
| EC-5.3 | O usuário fecha o navegador com pendências. | O sistema avisa antes de fechar. Pendências guardadas no dispositivo são enviadas na próxima abertura. |
| EC-5.4 | Abertura do produto sem conexão. | O produto não abre (uso sem conexão está fora do escopo) e informa o motivo. |

## 6. Microfone, afinador e gravador

| ID | Situação | Comportamento |
|---|---|---|
| EC-6.1 | Permissão negada. | Explicação e instrução de como liberar (FR-11.6, FR-13.7). |
| EC-6.2 | Sem microfone. | Mensagem específica; as ferramentas ficam indisponíveis. |
| EC-6.3 | Microfone desconectado durante o uso. | Afinador volta ao estado de espera. Gravação em andamento é encerrada e o trecho gravado até ali é oferecido ao usuário. |
| EC-6.4 | Ruído ou som sem altura definida. | O afinador não mostra nota e orienta a tocar uma corda de cada vez. |
| EC-6.5 | Metrônomo ou vídeo soando durante a afinação. | O afinador avisa que o som ambiente pode atrapalhar. |
| EC-6.6 | Espaço do dispositivo esgotado. | O gravador informa e pede que o usuário apague gravações. |
| EC-6.7 | Gravação atinge a duração máxima. | A gravação é encerrada com aviso e fica disponível para ouvir (FR-13.6). |
| EC-6.8 | Usuário abre o produto em outro dispositivo. | As gravações não aparecem; a tela explica por quê (FR-13.8). |

## 7. Progresso

| ID | Situação | Comportamento |
|---|---|---|
| EC-7.1 | Sem dados. | Explicação e caminho para a prática (FR-14.9). |
| EC-7.2 | Andamento registrado acima do alvo. | Barra cheia e texto "alvo atingido". |
| EC-7.3 | Alvo menor ou igual ao primeiro registro. | A barra mostra cheio se o último registro alcança o alvo, vazio caso contrário. |
| EC-7.4 | Último registro menor que o primeiro. | A barra fica vazia; os números mostram a queda sem julgamento. |
| EC-7.5 | Um único registro. | A linha mostra o valor, o alvo e "1 registro". |
| EC-7.6 | Exercício excluído com histórico. | Aparece com o nome que tinha, identificado como excluído (FR-2.10). |
| EC-7.7 | Duas sessões no mesmo dia (dia atual e outro dia praticado por FR-9.3). | Os minutos somam no dia em que foram praticados. Ver Q-17. |

## 8. Galeria

| ID | Situação | Comportamento |
|---|---|---|
| EC-8.1 | Galeria sem publicações de usuários. | Mostra os planos da equipe e convida a publicar. |
| EC-8.2 | Busca sem resultados. | Mensagem com sugestão de limpar filtros. |
| EC-8.3 | Publicação retirada enquanto outro usuário a visualiza. | Ao tentar copiar, o sistema informa que o plano não está mais disponível. |
| EC-8.4 | Cópia falha no meio. | Nada é criado na conta (operação tudo ou nada); o usuário pode tentar de novo. |
| EC-8.5 | Copiar o mesmo plano duas vezes. | O sistema avisa que já existe uma cópia e pergunta se o usuário quer outra. |
| EC-8.6 | Publicação com links de vídeo ou áudio quebrados. | Quem copia vê os mesmos indicadores de indisponível (EC-2.2, EC-2.4). Pode denunciar por link quebrado. |
| EC-8.7 | Autor exclui a conta. | As publicações saem da galeria; as cópias permanecem com o nome do autor no momento da cópia. |
| EC-8.8 | O autor edita o plano depois de publicar. | A galeria mostra o retrato publicado; o plano indica que há alterações não publicadas (FR-15.12). |
| EC-8.9 | Usuário tenta denunciar o próprio plano. | A ação não é oferecida. |
| EC-8.10 | Denúncia falha ao ser encaminhada. | O denunciante recebe a confirmação; o reenvio é automático (NFR-2.5). |
| EC-8.11 | Texto ou endereço malicioso em uma publicação. | Exibido como texto simples; endereços fora do protocolo seguro não são aceitos (NFR-3.5). |

## 9. Idioma

| ID | Situação | Comportamento |
|---|---|---|
| EC-9.1 | Texto do usuário em idioma diferente do da interface. | Exibido como escrito (FR-18.4). |
| EC-9.2 | Conteúdo da equipe ainda sem tradução para um idioma. | Exibido no idioma disponível, sem deixar a tela vazia. |
| EC-9.3 | Troca de idioma com formulário em edição. | O que foi digitado é preservado. |
