# Requisitos funcionais

Os requisitos estão agrupados por área. Cada um descreve um comportamento observável. Onde o texto registra uma decisão que não veio do design nem da entrevista, há uma marca *[Premissa: A-n]* que aponta para `09-assumptions-and-open-questions.md`.

Origem: **D** vem do design, **E** vem da entrevista, **P** é premissa desta especificação.

## FR-1. Acesso e conta

| ID | Requisito | Origem |
|---|---|---|
| FR-1.1 | A tela de entrada apresenta o produto em poucas linhas e oferece um único meio de acesso: "Entrar com Google". | D |
| FR-1.2 | A tela de entrada informa que o acesso é feito com conta de rede social e que, por enquanto, só Google é aceito. Informa também quais dados da conta são usados (nome, e-mail, foto) e traz os links para os termos de uso e a política de privacidade. | D |
| FR-1.3 | Quando um visitante não conectado tenta abrir qualquer tela interna, o sistema o leva à tela de entrada e mostra o aviso de área restrita. | D |
| FR-1.4 | Nenhuma tela interna, dado de usuário ou conteúdo da galeria é visível a quem não está conectado. *[Premissa: A-1]* | P |
| FR-1.5 | No primeiro acesso confirmado pelo provedor, o sistema cria a conta com o nome, o e-mail e a foto recebidos. Nos acessos seguintes, reconhece a conta existente e atualiza nome e foto. | E |
| FR-1.6 | Depois de entrar, o usuário chega à tela que tentou abrir; se não havia destino, chega ao Plano. | P |
| FR-1.7 | Se o usuário fecha a janela do provedor antes de concluir, a tela de entrada mostra "Login cancelado", informa que nada foi alterado e troca o botão para "Tentar de novo com Google". | D |
| FR-1.8 | Se o provedor não confirma o acesso, a tela de entrada mostra "Não foi possível entrar", orienta a verificar a conexão e tentar de novo, e troca o botão para "Tentar de novo com Google". | D |
| FR-1.9 | Todas as telas internas mostram, no topo, o menu de conta com a foto e o nome do usuário. Aberto, o menu mostra foto, nome, e-mail, o provedor usado e as ações "Sair" e "Excluir conta". | D, P |
| FR-1.10 | "Sair" encerra a sessão de acesso neste dispositivo e leva à tela de entrada. | D |
| FR-1.11 | "Excluir conta" explica o que será apagado (exercícios, planos, histórico, publicações na galeria), pede confirmação explícita e, confirmada, apaga os dados e encerra a sessão. Cópias que outros usuários fizeram de planos publicados não são afetadas. *[Premissa: A-2]* | P |
| FR-1.12 | O menu de conta fecha ao acionar o botão de novo, ao clicar fora dele e com a tecla Esc. | P |
| FR-1.14 | O usuário obtém, pelo menu de conta, uma cópia dos próprios dados: exercícios, planos, registros de andamento e sessões concluídas. *[Premissa: A-22]* | P |
| FR-1.13 | O menu principal das telas internas tem cinco destinos: Plano, Praticar, Exercícios, Galeria e Progresso. O destino atual fica destacado. | D, E |

## FR-2. Biblioteca de exercícios

| ID | Requisito | Origem |
|---|---|---|
| FR-2.1 | A lista de exercícios mostra os exercícios do usuário e os exercícios modelo da equipe, cada um identificado como "seu exercício" ou "modelo". | D |
| FR-2.2 | Cada item mostra nome, categoria, duração padrão, andamento inicial e alvo, e um resumo do material anexado (número de vídeos, número de áudios, tablatura, braço) ou "Só instruções". | D |
| FR-2.3 | As categorias são fixas: Aquecimento, Técnica, Teoria, Repertório, Improviso, Ouvido. Cada categoria tem uma cor e é sempre acompanhada do nome. | D |
| FR-2.4 | O usuário busca por nome e filtra por categoria. A lista informa quantos exercícios está mostrando do total. Sem resultados, mostra uma mensagem que orienta a limpar o filtro ou criar um exercício. | D |
| FR-2.5 | O usuário edita um exercício seu a partir da lista; o editor abre com os dados do exercício. | D |
| FR-2.6 | "Novo exercício" abre o editor vazio. | D |
| FR-2.7 | "Personalizar" em um exercício modelo abre o editor com os dados do modelo; ao salvar, o sistema cria um exercício do usuário e o modelo permanece inalterado. | D |
| FR-2.8 | O usuário exclui um exercício seu em dois passos: aciona "Excluir" e confirma. Exercícios modelo não podem ser excluídos. | D |
| FR-2.9 | Excluir um exercício que está em uso em blocos de algum plano exige uma confirmação que informa em quantos blocos ele aparece. Confirmada a exclusão, esses blocos são removidos dos planos. *[Premissa: A-3]* | P |
| FR-2.10 | O histórico de andamento de um exercício excluído é mantido na tela de Progresso, identificado pelo nome que o exercício tinha. *[Premissa: A-4]* | P |

## FR-3. Editor de exercício: informações gerais

| ID | Requisito | Origem |
|---|---|---|
| FR-3.1 | O exercício tem um nome obrigatório. | D |
| FR-3.2 | O exercício pertence a exatamente uma categoria. | D |
| FR-3.3 | O exercício tem duração padrão em minutos, ajustável em passos de 5, de 5 a 120. | D |
| FR-3.4 | O exercício tem andamento inicial e andamento alvo em batidas por minuto, de 40 a 240. | D |
| FR-3.5 | O exercício tem um texto livre de instruções e pontos de atenção. | D |
| FR-3.6 | Vídeos, áudios, tablatura e braço são opcionais e independentes entre si. | D |
| FR-3.7 | Um painel de resumo mostra como o exercício aparece no plano (categoria, nome, duração, andamentos) e o material anexado (número de trechos de vídeo, número de áudios, estado da tablatura, descrição do braço). | D |
| FR-3.8 | "Salvar" grava o exercício na biblioteca e confirma na tela, com um caminho de volta à lista. | D |
| FR-3.9 | Salvar sem nome é recusado com uma mensagem junto ao campo. | D |
| FR-3.10 | Ao tentar sair do editor com alterações não salvas, o sistema pede confirmação. | P |
| FR-3.11 | Salvar a edição de um exercício atualiza o material mostrado em todos os blocos que o usam. Duração, andamentos, ferramentas e notas de cada bloco não mudam. | P |
| FR-3.12 | Dois exercícios do mesmo usuário podem ter o mesmo nome; o sistema avisa da repetição ao salvar, sem impedir. *[Premissa: A-5]* | P |

## FR-4. Editor de exercício: trechos de vídeo

| ID | Requisito | Origem |
|---|---|---|
| FR-4.1 | O usuário adiciona um trecho informando o link de um vídeo do YouTube, o início, o fim e, opcionalmente, um nome para o trecho. | D |
| FR-4.2 | Início e fim são informados em minutos e segundos (por exemplo 2:15). Início vazio vale zero. | D |
| FR-4.3 | O sistema recusa o trecho, com mensagem específica, quando o link não é reconhecido como vídeo do YouTube, quando um tempo não está no formato esperado ou quando o fim não vem depois do início. | D |
| FR-4.4 | Um exercício pode ter vários trechos, do mesmo vídeo ou de vídeos diferentes. Cada trecho aparece na lista com miniatura do vídeo, nome, intervalo e duração. | D |
| FR-4.5 | Cada trecho tem a opção "Repetir trecho", que define se a reprodução volta ao início ao chegar ao fim. | D |
| FR-4.6 | O usuário remove um trecho da lista. | D |
| FR-4.7 | O usuário pré-visualiza o trecho no editor, no mesmo player da sessão. | P |
| FR-4.8 | Um trecho sem nome recebe um nome padrão numerado. | D |

## FR-5. Editor de exercício: áudios

| ID | Requisito | Origem |
|---|---|---|
| FR-5.1 | O usuário adiciona um áudio informando o link de um arquivo de áudio externo e, opcionalmente, início, fim e nome. O sistema não recebe arquivos de áudio. | E |
| FR-5.2 | Sem início e fim, o áudio vale por inteiro. Só com início, vale daquele ponto em diante. | D |
| FR-5.3 | O sistema recusa, com mensagem específica, um endereço que não é um link completo e seguro, um tempo fora do formato ou um fim que não vem depois do início. | D |
| FR-5.4 | Cada áudio tem um tipo: "Backing track" ou "Referência". O usuário alterna o tipo na lista. | D |
| FR-5.5 | Cada áudio aparece na lista com nome, origem (o domínio do link) e intervalo, e pode ser removido. Áudio sem nome recebe o domínio como nome. | D |
| FR-5.6 | Quando o link aponta diretamente para um arquivo de áudio reproduzível, o sistema o toca em um player incorporado que respeita início e fim. Quando não consegue tocar, oferece abrir o link em outra aba. *[Premissa: A-6]* | P |

## FR-6. Editor de exercício: tablatura

| ID | Requisito | Origem |
|---|---|---|
| FR-6.1 | A tablatura é uma pauta gráfica de seis cordas, dividida em compassos, com a contagem dos tempos acima da pauta. | D |
| FR-6.2 | O usuário escolhe o compasso: 4/4, 3/4 ou 6/8. Em 4/4 cada compasso tem 16 posições; em 3/4 e 6/8, 12 posições. | D |
| FR-6.3 | O usuário escolhe a afinação: padrão, drop D ou meio tom abaixo. Os nomes das cordas na pauta acompanham a afinação. | D |
| FR-6.4 | A afinação escolhida vale também para o braço do mesmo exercício. | D |
| FR-6.5 | O usuário seleciona uma posição clicando na corda e no ponto do compasso. A posição selecionada fica destacada e é descrita em texto (corda, compasso, posição, casa). | D |
| FR-6.6 | O usuário escreve a casa pelo teclado numérico na tela ou pelo teclado físico. Casas vão de 0 a 24; dois dígitos são aceitos em sequência. *[Premissa: A-21]* | D |
| FR-6.7 | As setas do teclado movem a seleção entre posições e cordas. Backspace e Delete apagam a nota selecionada. | D |
| FR-6.8 | O usuário marca uma técnica na nota selecionada: hammer-on, pull-off, slide, bend ou vibrato. A marca aparece junto ao número. Marcar a mesma técnica de novo a remove. | D |
| FR-6.9 | O usuário marca uma nota como abafada, representada por "x" no lugar do número. | D |
| FR-6.10 | O usuário adiciona um compasso ao fim e remove o último compasso. Remover apaga as notas desse compasso. O mínimo é um compasso. | D |
| FR-6.11 | "Limpar" apaga todas as notas e mantém os compassos. | D |
| FR-6.12 | A pauta quebra de linha a cada dois compassos e rola horizontalmente em telas estreitas. | D |
| FR-6.13 | Trocar o compasso reorganiza as posições; notas que ficarem além do último compasso deixam de ser exibidas e são descartadas ao salvar. O sistema avisa antes de trocar quando isso vai acontecer. | P |

## FR-7. Editor de exercício: braço da guitarra

O braço define o que a ferramenta "Braço e escalas" mostra na prática.

### Conteúdo

| ID | Requisito | Origem |
|---|---|---|
| FR-7.1 | O usuário escolhe o que mostrar: escala, acorde ou arpejo, escala com acorde em camadas, ou desenho manual. | D |
| FR-7.2 | O usuário escolhe a tônica entre as doze notas. | D |
| FR-7.3 | Em escala, o usuário escolhe entre: maior, dórico, frígio, lídio, mixolídio, menor natural, lócrio, menor harmônica, menor melódica, pentatônica menor, pentatônica maior e blues. | D |
| FR-7.4 | Em acorde ou arpejo, o usuário escolhe entre: maior, menor, diminuto, aumentado, sus2, sus4, maior com sétima maior, dominante, menor com sétima, meio-diminuto, diminuto com sétima, menor com sétima maior, maior com sexta, menor com sexta, com nona e dominante com nona. | D |
| FR-7.5 | Em camadas, o usuário escolhe a escala, a tônica da escala, o acorde e a tônica do acorde. As notas do acorde aparecem em primeiro plano; as demais notas da escala aparecem menores e esmaecidas. | D |
| FR-7.6 | Em camadas, os graus são contados a partir da tônica do acorde. | D |

### Graus

| ID | Requisito | Origem |
|---|---|---|
| FR-7.7 | Uma grade mostra os doze intervalos a partir da tônica, com duas ações por intervalo: mostrar e destacar. | D |
| FR-7.8 | Os intervalos que pertencem à escala ou ao acorde escolhido estão sempre mostrados e identificados como tal. | D |
| FR-7.9 | O usuário adiciona qualquer intervalo que não pertence à escala ou ao acorde; ele passa a ser mostrado e identificado como extra. | D |
| FR-7.10 | O usuário destaca qualquer intervalo mostrado. Tônica, terças, quintas e sétimas destacadas têm cores próprias; os demais intervalos destacados compartilham uma cor. A tônica está sempre destacada. | D |
| FR-7.11 | Atalhos destacam de uma vez as terças, as quintas ou as sétimas presentes, destacam todos os graus ou limpam extras e destaques. | D |
| FR-7.12 | Quando o desenho não tem sétima, um atalho a adiciona e destaca: sétima menor quando a terça é menor, sétima maior nos demais casos. | D |

### Região e apresentação

| ID | Requisito | Origem |
|---|---|---|
| FR-7.13 | O usuário escolhe a região: braço todo (casas 0 a 17), uma faixa de casas, uma forma CAGED ou uma posição por número de notas por corda. | D |
| FR-7.14 | Em faixa de casas, o usuário define a primeira e a última casa. | D |
| FR-7.15 | Em CAGED, o usuário escolhe a forma (C, A, G, E ou D) e o sistema mostra a região correspondente em torno da tônica, informando as casas abrangidas. | D |
| FR-7.16 | Em notas por corda, o usuário escolhe a posição. Escalas de sete notas usam três notas por corda; pentatônicas usam duas. A opção fica indisponível para acordes e para a escala blues. | D |
| FR-7.17 | O usuário liga e desliga cada uma das seis cordas; cordas desligadas não recebem notas e aparecem esmaecidas. | D |
| FR-7.18 | O usuário escolhe o texto dentro das notas: intervalo, nome da nota ou nenhum. | D |
| FR-7.19 | O usuário espelha o braço para canhotos. | D |
| FR-7.20 | Uma legenda abaixo do braço lista os tipos de marca presentes. Uma linha de estado informa como o desenho será identificado na prática e quantas notas tem. | D |

### Desenho manual

| ID | Requisito | Origem |
|---|---|---|
| FR-7.21 | No modo manual, o usuário escolhe o tipo de marca (nota, tônica, terça, quinta, sétima, destaque) e clica nas casas para aplicá-la. Clicar com a mesma marca remove a nota. | D |
| FR-7.22 | O usuário dá um nome ao desenho manual, pode partir da configuração automática anterior e pode limpar o braço. | D |
| FR-7.23 | Ao reabrir um exercício, o editor restaura a configuração completa do braço, e não apenas o desenho resultante. | D |

## FR-8. Plano de estudos

### Planos

| ID | Requisito | Origem |
|---|---|---|
| FR-8.1 | O usuário pode ter vários planos. Exatamente um é o plano ativo, usado em "Praticar". *[Premissa: A-7]* | P |
| FR-8.2 | Sem nenhum plano, a tela Plano mostra dois caminhos: escolher um plano pronto na galeria ou criar um plano vazio. | P |
| FR-8.3 | O usuário cria, renomeia, duplica e exclui planos. Excluir pede confirmação. | P |
| FR-8.4 | O usuário vê a lista dos seus planos, com a indicação de qual é o ativo e de quais estão publicados, e troca o plano ativo. | P |

### Semana e blocos

| ID | Requisito | Origem |
|---|---|---|
| FR-8.5 | O plano é uma semana de sete dias, de segunda a domingo, que se repete. | D |
| FR-8.6 | O dia atual, no fuso do usuário, aparece marcado como hoje. *[Premissa: A-17]* | D |
| FR-8.7 | A tela mostra o total de minutos da semana, o número de dias com estudo e o total de cada dia, atualizados a cada alteração. | D |
| FR-8.8 | O usuário seleciona um dia; o dia selecionado é o destino dos novos blocos. | D |
| FR-8.9 | Acionar um exercício da biblioteca cria um bloco no fim do dia selecionado e seleciona esse bloco. | D |
| FR-8.10 | A biblioteca ao lado da semana tem busca por nome, filtro por categoria e um atalho para criar exercício. | D |
| FR-8.11 | O bloco selecionado mostra categoria, dia e nome do exercício, e permite ajustar duração (5 a 120 minutos), andamento inicial e andamento alvo (40 a 240). | D |
| FR-8.12 | Duração e andamentos do bloco começam com os padrões do exercício. Alterá-los no bloco vale só para aquele bloco. A tela explica essa regra. | D |
| FR-8.13 | O usuário liga, por bloco, as ferramentas disponíveis na prática: metrônomo, afinador, braço e escalas, gravador. | D |
| FR-8.14 | O usuário escreve notas por bloco. Cada bloco tem as suas. | D |
| FR-8.15 | O usuário move o bloco para cima e para baixo dentro do dia. | D |
| FR-8.16 | O usuário move o bloco para o dia anterior ou para o seguinte; o bloco vai para o fim do dia de destino. | D |
| FR-8.17 | O usuário duplica o bloco; a cópia fica logo abaixo e passa a ser a selecionada. | D |
| FR-8.18 | O usuário remove o bloco. | D |
| FR-8.19 | Um dia sem blocos aparece como descanso. | D |
| FR-8.20 | O mesmo exercício pode aparecer em vários blocos, no mesmo dia ou em dias diferentes. | D |
| FR-8.21 | Toda alteração no plano é gravada sem ação de salvar. | D |
| FR-8.22 | "Praticar hoje" leva à sessão do dia atual. | D |

## FR-9. Sessão de prática

### Estrutura

| ID | Requisito | Origem |
|---|---|---|
| FR-9.1 | A sessão é formada pelos blocos do dia atual no plano ativo, na ordem do plano. | D |
| FR-9.2 | O cabeçalho mostra o dia, o número de blocos, o total de minutos e uma barra de progresso com os minutos dos blocos concluídos sobre o total. | D |
| FR-9.3 | Se o dia atual não tem blocos, a sessão informa que é dia de descanso e oferece praticar os blocos de outro dia da semana. *[Premissa: A-8]* | P |
| FR-9.4 | A lista de blocos mostra, para cada um, nome, categoria, duração e estado: pendente, em andamento ou concluído. O usuário seleciona qualquer bloco. | D |
| FR-9.5 | O bloco em foco mostra categoria, duração, nome, instruções do exercício e, se houver, as notas do bloco. | D |

### Cronômetro

| ID | Requisito | Origem |
|---|---|---|
| FR-9.6 | Cada bloco tem um cronômetro regressivo que começa na duração do bloco. O usuário inicia e pausa. Trocar de bloco pausa o cronômetro e preserva o tempo restante. | D |
| FR-9.7 | "Reiniciar cronômetro" devolve o tempo do bloco à duração inicial e o marca como não concluído. | D |
| FR-9.8 | Quando o tempo chega a zero, o sistema emite um sinal sonoro e mostra uma mensagem que oferece concluir o bloco ou reiniciar o cronômetro. | D |
| FR-9.9 | "Concluir bloco" marca o bloco como concluído e leva ao próximo. O usuário pode concluir antes de o tempo acabar e pode ir a outro bloco sem concluir o atual. | D |

### Material do exercício

| ID | Requisito | Origem |
|---|---|---|
| FR-9.10 | A seção de material aparece quando o exercício do bloco tem tablatura, vídeo ou áudio. | D |
| FR-9.11 | A tablatura aparece em modo de leitura, com compasso, afinação, contagem e técnicas como foram escritas. | D |
| FR-9.12 | Os trechos de vídeo aparecem em um player incorporado. O usuário escolhe o trecho; a reprodução começa no início do trecho e termina no fim. | D, E |
| FR-9.13 | O player mostra a posição dentro do trecho e oferece: tocar e pausar, voltar ao início do trecho, repetir o trecho e velocidade de 0,5×, 0,75× ou 1×. | D |
| FR-9.14 | "Repetir trecho" começa como foi definido no exercício e pode ser alterado durante a prática sem mudar o exercício. | D |
| FR-9.15 | O player oferece abrir o vídeo no YouTube, no ponto de início do trecho. | D |
| FR-9.16 | Os áudios aparecem com nome, tipo e intervalo. Áudios reproduzíveis tocam em player incorporado; os demais abrem em outra aba. | D, P |
| FR-9.17 | O som do metrônomo pode ser silenciado automaticamente enquanto um vídeo ou áudio toca; a opção é do usuário. *[Premissa: A-9]* | P |

### Encerramento

| ID | Requisito | Origem |
|---|---|---|
| FR-9.18 | Concluído o último bloco pendente, o sistema mostra o resumo da sessão: blocos, minutos e andamentos registrados no dia, com caminhos para o Progresso e para o Plano. | D |
| FR-9.19 | O sistema grava a sessão concluída com data, minutos e número de blocos. | D |
| FR-9.20 | O estado da sessão do dia (blocos concluídos, tempo restante de cada bloco) é preservado se o usuário sai e volta no mesmo dia. No dia seguinte, a sessão começa do zero. | P |
| FR-9.21 | Alterar o plano durante uma sessão em andamento reflete na sessão ao reabri-la: blocos novos entram como pendentes; blocos removidos saem. | P |

## FR-10. Metrônomo

| ID | Requisito | Origem |
|---|---|---|
| FR-10.1 | O metrônomo mostra o andamento atual e permite ajustá-lo em passos de 1 e de 5, entre 40 e 240. | D |
| FR-10.2 | Ao abrir um bloco, o andamento começa no último andamento limpo registrado para o exercício; sem registro, começa no andamento inicial do bloco. A tela informa de onde veio o valor e qual é o alvo. | D |
| FR-10.3 | O usuário liga e desliga o metrônomo. Ligado, emite um clique por tempo, com som distinto no primeiro tempo do compasso, e acende um indicador por tempo. | D |
| FR-10.4 | O usuário escolhe o compasso: 2/4, 3/4, 4/4 ou 6/8. | D |
| FR-10.5 | O usuário define o andamento tocando o botão de tap no ritmo desejado. | D |
| FR-10.6 | O metrônomo é independente do cronômetro: pode tocar com o cronômetro parado e vice-versa. | D |

## FR-11. Afinador

| ID | Requisito | Origem |
|---|---|---|
| FR-11.1 | Antes de pedir o uso do microfone, o sistema explica para que ele serve. | P |
| FR-11.2 | Com o microfone liberado, o afinador mostra a nota detectada, a frequência e o desvio em relação à nota mais próxima, com um ponteiro que fica no centro quando a corda está afinada. | D, E |
| FR-11.3 | O usuário pode escolher a corda que está afinando; o afinador passa a comparar com a nota dessa corda. | D |
| FR-11.4 | As notas de referência seguem a afinação definida no exercício do bloco. | P |
| FR-11.5 | O afinador indica o estado afinado também por texto, não só pela posição do ponteiro. | P |
| FR-11.6 | Sem microfone ou com a permissão negada, o afinador mostra o motivo e como resolver. O restante da sessão continua disponível. | P |

## FR-12. Braço e escalas na prática

| ID | Requisito | Origem |
|---|---|---|
| FR-12.1 | A ferramenta mostra o desenho definido no exercício, com as mesmas cores, textos, orientação e legenda. | D |
| FR-12.2 | O braço é recortado na região das casas usadas, com no mínimo cinco casas, e informa as casas mostradas. | D |
| FR-12.3 | Quando o exercício não tem desenho, a ferramenta informa isso e leva à edição do exercício. *[Premissa: A-10]* | P |

## FR-13. Gravador

| ID | Requisito | Origem |
|---|---|---|
| FR-13.1 | Com o microfone liberado, o usuário inicia e encerra uma gravação. Durante a gravação, a tela indica que está gravando e o tempo decorrido. | D, E |
| FR-13.2 | Encerrada a gravação, o usuário a ouve na própria tela. | E |
| FR-13.3 | O usuário mantém ou descarta cada gravação. | P |
| FR-13.4 | As gravações mantidas ficam associadas ao exercício, com data e hora, e podem ser ouvidas e apagadas em sessões futuras neste mesmo dispositivo. | E, P |
| FR-13.5 | As gravações ficam guardadas apenas no dispositivo do usuário. O sistema não as recebe, não as publica e não as inclui em cópias de planos. *[Premissa: A-11]* | P |
| FR-13.6 | Cada gravação tem duração máxima, e o usuário é avisado ao atingi-la. *[Premissa: A-12]* | P |
| FR-13.7 | Sem microfone ou com a permissão negada, o gravador mostra o motivo e como resolver. | P |
| FR-13.8 | A tela informa que as gravações existem só neste dispositivo e podem ser perdidas se os dados do navegador forem apagados. | P |

## FR-14. Registro de andamento e progresso

| ID | Requisito | Origem |
|---|---|---|
| FR-14.1 | Em cada bloco, o usuário registra o andamento atual do metrônomo como andamento limpo. O registro guarda exercício, andamento, data e hora. | D |
| FR-14.2 | O bloco mostra os registros anteriores do exercício, do mais antigo ao mais recente, com data. | D |
| FR-14.3 | O usuário apaga um registro feito por engano. | P |
| FR-14.4 | Os registros pertencem ao exercício, não ao bloco: o mesmo exercício em blocos diferentes compartilha o histórico. | D |
| FR-14.5 | A tela Progresso está no menu principal. | D |
| FR-14.6 | A tela mostra três números da semana atual: minutos em sessões concluídas, sessões concluídas e andamentos registrados. | D |
| FR-14.7 | A tela mostra os minutos por dia da semana atual, de segunda a domingo, com o dia atual destacado e o valor exato de cada dia disponível ao apontar ou focar. | D |
| FR-14.8 | Para cada exercício com registro, a tela mostra o último andamento, o alvo, o primeiro andamento, o número de registros, quanto falta para o alvo e uma barra que representa o caminho do primeiro registro ao alvo. Alvo atingido é indicado em texto. | D |
| FR-14.9 | Sem dados, a tela explica como eles aparecem e leva à prática. | D |
| FR-14.10 | O usuário consulta semanas anteriores. *[Premissa: A-13]* | P |
| FR-14.11 | O alvo usado em FR-14.8 é o do bloco mais recente do exercício no plano ativo; sem bloco, o alvo padrão do exercício. | P |

## FR-15. Galeria pública

### Publicar

| ID | Requisito | Origem |
|---|---|---|
| FR-15.1 | O usuário publica um plano seu que tenha ao menos um bloco. | E |
| FR-15.2 | Ao publicar, informa título, descrição, nível (iniciante, intermediário, avançado) e assuntos. *[Premissa: A-20]* | P |
| FR-15.3 | Antes de confirmar, o sistema mostra o que se torna público: a semana com seus blocos, os exercícios completos (instruções, links de vídeo e de áudio, tablatura, braço) e o nome de exibição do autor. Notas dos blocos, histórico de andamento, gravações e e-mail não são publicados. | E, P |
| FR-15.4 | Confirmada, a publicação aparece na galeria para todos os usuários conectados. | E |
| FR-15.12 | O autor atualiza a publicação com o estado atual do plano. Enquanto não atualiza, a galeria mostra o estado da última publicação. *[Premissa: A-19]* | P |
| FR-15.13 | O autor retira a publicação da galeria a qualquer momento. | P |

### Encontrar e copiar

| ID | Requisito | Origem |
|---|---|---|
| FR-15.5 | A galeria lista as publicações com título, autor, nível, assuntos, dias de estudo por semana e minutos por semana. O usuário busca por texto no título e na descrição. | E, P |
| FR-15.6 | O usuário filtra por nível e por assunto e separa planos da equipe de planos de usuários. | P |
| FR-15.7 | Abrir uma publicação mostra a semana e os exercícios em modo de leitura, incluindo vídeos, áudios, tablatura e braço. | P |
| FR-15.8 | A galeria ordena as publicações da mais recente para a mais antiga. *[Premissa: A-14]* | P |
| FR-15.9 | "Copiar para minha conta" cria, na conta do usuário, um plano e uma cópia de cada exercício usado, com todo o material. | E |
| FR-15.10 | Se o usuário já tem um exercício com o mesmo nome de um copiado, os dois são mantidos e o copiado recebe uma marca no nome que identifica a origem. | P |
| FR-15.11 | Depois de copiar, o sistema pergunta se o plano copiado passa a ser o plano ativo. | P |
| FR-15.14 | A cópia é independente: alterações ou a retirada do original não a afetam, e alterações na cópia não afetam o original. *[Premissa: A-25]* | P |
| FR-15.15 | O plano copiado registra de qual publicação e de qual autor veio, e mostra essa origem ao dono da cópia. | P |
| FR-15.16 | O usuário não vê, na galeria, os próprios planos como se fossem de terceiros: eles aparecem identificados como seus. | P |

## FR-16. Conteúdo da equipe

| ID | Requisito | Origem |
|---|---|---|
| FR-16.1 | O produto traz exercícios modelo, visíveis na biblioteca de todos os usuários, que não podem ser editados nem excluídos, apenas personalizados (FR-2.7). | D |
| FR-16.2 | O produto traz planos prontos, mostrados na galeria em uma área própria e identificados como da equipe. | E |
| FR-16.3 | Planos prontos são copiados como qualquer publicação (FR-15.9). | E |
| FR-16.4 | O conteúdo da equipe existe em português e em inglês e é mostrado no idioma da interface. | E, P |
| FR-16.5 | O conteúdo da equipe é carregado e atualizado por fora das telas do produto. Atualizações não alteram cópias já feitas. | E, P |

## FR-17. Denúncias

| ID | Requisito | Origem |
|---|---|---|
| FR-17.1 | Toda publicação de usuário na galeria tem a ação "Denunciar". | E |
| FR-17.2 | O denunciante escolhe um motivo (conteúdo impróprio, violação de direito autoral, link quebrado ou malicioso, outro) e pode escrever um comentário. | P |
| FR-17.3 | O sistema confirma o recebimento ao denunciante. | P |
| FR-17.4 | O sistema encaminha cada denúncia à equipe por um canal externo, com a publicação, o autor, o motivo, o comentário e o denunciante. | E |
| FR-17.5 | O mesmo usuário não denuncia a mesma publicação mais de uma vez; a ação passa a indicar que a denúncia já foi feita. | P |
| FR-17.6 | A equipe retira uma publicação da galeria por fora das telas do produto. A retirada vale imediatamente. | E |
| FR-17.7 | O autor de uma publicação retirada pela equipe vê essa informação junto ao plano e não consegue republicá-lo sem alterá-lo. *[Premissa: A-15]* | P |
| FR-17.8 | Uma publicação denunciada continua visível até a decisão da equipe. *[Premissa: A-16]* | P |

## FR-18. Idioma

| ID | Requisito | Origem |
|---|---|---|
| FR-18.1 | A interface está disponível em português e em inglês. | E |
| FR-18.2 | No primeiro acesso, o idioma segue a preferência do navegador; se não for nenhum dos dois, usa inglês. | P |
| FR-18.3 | O usuário troca o idioma no menu de conta; a escolha fica gravada na conta. | P |
| FR-18.4 | O conteúdo criado por usuários (nomes, instruções, descrições) não é traduzido e aparece como foi escrito. | P |
| FR-18.5 | Nomes de notas em cifra (C, D, E...) e intervalos (1, ♭3, 5...) são iguais nos dois idiomas. Nomes de escalas, acordes, categorias e dias da semana são traduzidos. | P |
