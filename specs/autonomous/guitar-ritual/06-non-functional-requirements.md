# Requisitos não funcionais

Os números deste arquivo são propostas desta especificação, dimensionadas para a escala informada na entrevista (até mil usuários no primeiro ano). Nenhum deles foi medido. Todos devem ser confirmados pela equipe antes de virar critério de aceite (Q-15).

## NFR-1. Desempenho

| ID | Requisito |
|---|---|
| NFR-1.1 | As telas Plano, Exercícios, Galeria e Progresso ficam utilizáveis em até 2 segundos em uma conexão doméstica comum. |
| NFR-1.2 | A sessão de prática fica utilizável em até 2 segundos. O player de vídeo e os áudios carregam depois, sem bloquear cronômetro e metrônomo. |
| NFR-1.3 | Alterações no plano e no editor de exercício aparecem na tela imediatamente; a gravação acontece em segundo plano. |
| NFR-1.4 | A busca na biblioteca e na galeria responde enquanto o usuário digita, sem ação de confirmar. |

## NFR-2. Escala e disponibilidade

| ID | Requisito |
|---|---|
| NFR-2.1 | O produto atende até mil usuários cadastrados e cem usuários simultâneos sem degradação perceptível. |
| NFR-2.2 | Por usuário, o produto suporta ao menos 500 exercícios, 50 planos e cinco anos de histórico de andamento. |
| NFR-2.3 | A galeria suporta ao menos 5 mil publicações com busca e filtro dentro de NFR-1.1. |
| NFR-2.4 | O produto fica disponível 99,5% do tempo em cada mês, fora janelas de manutenção anunciadas. |
| NFR-2.5 | Nenhuma denúncia é perdida: denúncias cujo encaminhamento falha são reenviadas até a confirmação. |
| NFR-2.6 | Os dados dos usuários têm cópia de segurança diária, com recuperação testada. |

## NFR-3. Segurança

| ID | Requisito |
|---|---|
| NFR-3.1 | Toda comunicação entre o dispositivo e o produto é cifrada. |
| NFR-3.2 | O produto não guarda senha de usuário. A identidade é sempre confirmada pelo provedor (INT-1). |
| NFR-3.3 | Um usuário só lê e altera os próprios exercícios, planos, registros e sessões. O conteúdo de outros usuários só é acessível por meio de publicações na galeria. |
| NFR-3.4 | A sessão de acesso expira após um período de inatividade e pode ser encerrada pelo usuário (FR-1.10). |
| NFR-3.5 | Todo texto e todo endereço informado por usuários é tratado como dado não confiável ao ser exibido a outros usuários, em especial na galeria. Endereços de áudio só são aceitos com protocolo seguro. |
| NFR-3.6 | As operações da equipe (INT-7) exigem identidade própria e autorização explícita, separadas das contas de usuário comuns. |
| NFR-3.7 | O produto limita a frequência de ações que podem ser abusadas: publicações, cópias e denúncias por usuário por período. |

## NFR-4. Privacidade

| ID | Requisito |
|---|---|
| NFR-4.1 | O produto coleta do provedor apenas nome, e-mail e foto. |
| NFR-4.2 | O e-mail nunca é exibido a outros usuários. |
| NFR-4.3 | Publicar um plano exige confirmação depois de o usuário ver exatamente o que se torna público (FR-15.3). |
| NFR-4.4 | O áudio do microfone não sai do dispositivo (INT-4). |
| NFR-4.5 | O usuário obtém uma cópia dos próprios dados e exclui a conta sem depender de atendimento (FR-1.11). |
| NFR-4.6 | Os dados de medição de uso (INT-8) não contêm o conteúdo de exercícios, notas ou planos. |
| NFR-4.7 | A identidade do denunciante é conhecida pela equipe e nunca é mostrada ao autor da publicação. |

## NFR-5. Acessibilidade

O produto atende às diretrizes internacionais de acessibilidade para conteúdo web no nível intermediário (AA).

| ID | Requisito |
|---|---|
| NFR-5.1 | Toda ação é possível só com teclado, com foco visível e ordem de navegação coerente com a leitura. |
| NFR-5.2 | Todo controle tem nome acessível. Botões só com ícone têm rótulo textual. |
| NFR-5.3 | Controles de alternância informam o estado (ligado ou desligado, selecionado ou não) às tecnologias assistivas. |
| NFR-5.4 | A pauta da tablatura e o braço são operáveis por teclado: cada posição informa corda, compasso ou casa, e conteúdo. |
| NFR-5.5 | Nenhuma informação depende só de cor. Categorias têm nome; graus no braço têm texto e legenda; estados de bloco têm texto. |
| NFR-5.6 | Todas as telas funcionam de 320 a 1920 pontos de largura. Em telas estreitas, colunas empilham e áreas largas (semana, tablatura, braço, grade de graus) rolam dentro da própria caixa. |
| NFR-5.7 | Texto tem contraste mínimo de 4,5 para 1 com o fundo; texto grande e elementos gráficos essenciais, 3 para 1. |
| NFR-5.8 | Alvos de toque têm no mínimo 44 pontos, exceto as células da tablatura e do braço, que têm alternativa por teclado e pelo teclado numérico na tela. |
| NFR-5.9 | Avisos que surgem sem ação do usuário (tempo do bloco esgotado, erro de validação, login cancelado) são anunciados às tecnologias assistivas. |
| NFR-5.10 | O aviso de tempo esgotado é sonoro e visual. O clique do metrônomo tem equivalente visual (FR-10.3). |
| NFR-5.11 | O produto respeita a preferência do sistema por movimento reduzido. |

## NFR-6. Internacionalização

| ID | Requisito |
|---|---|
| NFR-6.1 | Todo texto da interface existe em português e em inglês. Nenhum texto fica fixo em um idioma. |
| NFR-6.2 | Datas, horas e números seguem o formato do idioma escolhido. |
| NFR-6.3 | Incluir um terceiro idioma não exige mudar o comportamento do produto, só fornecer os textos. |
| NFR-6.4 | Textos com plural e com valores inseridos (por exemplo "3 exercícios de 11") são corretos nos dois idiomas. |
| NFR-6.5 | A interface acomoda textos até 40% mais longos que os do design sem cortar nem sobrepor. |

## NFR-7. Observabilidade

| ID | Requisito |
|---|---|
| NFR-7.1 | A equipe acompanha as métricas M-1 a M-4 sem consultar dados brutos. |
| NFR-7.2 | Erros que impedem uma ação do usuário são registrados com contexto suficiente para reprodução, sem dados pessoais além do identificador do usuário. |
| NFR-7.3 | A equipe é alertada quando a entrada pelo provedor falha acima de um limite ou quando o encaminhamento de denúncias acumula pendências. |
| NFR-7.4 | Toda operação da equipe (INT-7) gera um registro permanente com autor, data e alvo. |

## NFR-8. Conformidade

| ID | Requisito |
|---|---|
| NFR-8.1 | O tratamento de dados pessoais segue a Lei Geral de Proteção de Dados brasileira. Como a interface existe em inglês e o acesso é aberto, a equipe avalia a aplicação de legislações de outros países (Q-11). |
| NFR-8.2 | Termos de uso e política de privacidade estão publicados e acessíveis a partir da tela de entrada antes do primeiro acesso. |
| NFR-8.3 | Os termos de uso definem o que não pode ser publicado na galeria e a responsabilidade do usuário pelos links que publica. |
| NFR-8.4 | Existe um procedimento, fora do produto, para receber e atender pedidos de retirada de conteúdo por titulares de direitos. |
| NFR-8.5 | O uso do provedor de identidade e da plataforma de vídeo segue os termos de cada um. |
| NFR-8.6 | A idade mínima de uso é definida nos termos (Q-12). |

## NFR-9. Precisão de tempo e de áudio

Requisitos específicos do domínio. Uma ferramenta de estudo musical com tempo impreciso é pior do que nenhuma.

| ID | Requisito |
|---|---|
| NFR-9.1 | O intervalo entre cliques do metrônomo não varia mais que 5 milissegundos em relação ao andamento definido, inclusive com a aba em segundo plano e com vídeo tocando. |
| NFR-9.2 | O metrônomo não acumula atraso: depois de 10 minutos, o desvio total é inferior a um clique. |
| NFR-9.3 | O cronômetro do bloco não se atrasa quando a aba fica em segundo plano ou o dispositivo bloqueia a tela; ao voltar, mostra o tempo correto. |
| NFR-9.4 | O afinador detecta as notas das seis cordas nas três afinações suportadas, com resolução de 1 centésimo de semitom na exibição e erro inferior a 3 centésimos. |
| NFR-9.5 | O afinador reage a uma corda tocada em menos de 200 milissegundos. |
| NFR-9.6 | A reprodução de um trecho de vídeo começa a menos de 1 segundo do início definido e para ou repete a menos de 1 segundo do fim. |
| NFR-9.7 | O indicador visual de tempo do metrônomo acende junto com o clique, sem atraso perceptível. |
