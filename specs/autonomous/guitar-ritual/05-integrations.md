# Integrações

O produto depende de poucos sistemas externos. Dois deles foram fixados na entrevista e no design: o provedor de acesso (Google) e a plataforma de vídeo (YouTube). Os demais são descritos em nível lógico.

## INT-1. Provedor de identidade

**Propósito.** Confirmar quem é o usuário. O produto não tem cadastro próprio nem senha.

**Provedor na primeira versão.** Google. A integração é desenhada para aceitar outros provedores de rede social depois, sem mudar o restante do produto.

| Aspecto | Descrição |
|---|---|
| Direção | O produto encaminha o usuário ao provedor; o provedor devolve a confirmação da identidade. |
| Dados recebidos | Identificador da pessoa no provedor, nome, e-mail, foto. Nada além disso é pedido. |
| Dados enviados | Nenhum dado do usuário. |
| Frequência | A cada entrada e na renovação da sessão de acesso. |
| Falhas | Cancelamento pelo usuário (FR-1.7); recusa ou indisponibilidade do provedor (FR-1.8). Com o provedor indisponível, ninguém entra; quem já está conectado continua até a sessão de acesso expirar. |
| Regras do provedor | O botão de entrada segue as diretrizes de marca do provedor. |

**Consequência para o modelo.** A conta é identificada pelo par provedor e identificador no provedor, não pelo e-mail. Quando um segundo provedor existir, será preciso decidir como unir contas da mesma pessoa (Q-3).

## INT-2. Plataforma de vídeo

**Propósito.** Reproduzir trechos de vídeos dentro da sessão de prática e do editor.

**Plataforma na primeira versão.** YouTube, em player incorporado.

| Aspecto | Descrição |
|---|---|
| Direção | O produto pede ao player a reprodução de um vídeo e controla posição, pausa e velocidade. O player informa a posição atual e o estado. |
| Dados guardados pelo produto | Identificador do vídeo, início, fim, nome do trecho. O produto não guarda nem redistribui o vídeo. |
| Dados complementares | Miniatura e título do vídeo, para a lista de trechos. |
| Comportamentos exigidos | Começar em um ponto dado; detectar a chegada ao fim do trecho para parar ou repetir; velocidades de 0,5×, 0,75× e 1×. |
| Falhas | Vídeo removido, privado, com incorporação bloqueada pelo dono ou restrito por região: o player do produto mostra que o vídeo não está disponível e oferece abrir na plataforma (ver `08-edge-cases-and-error-handling.md`). |
| Regras da plataforma | O uso do player incorporado segue os termos da plataforma, inclusive quanto à exibição de anúncios e de controles próprios. |

## INT-3. Áudios externos

**Propósito.** Tocar backing tracks e áudios de referência que o usuário guarda em outro lugar.

| Aspecto | Descrição |
|---|---|
| Direção | O dispositivo do usuário busca o áudio diretamente no endereço informado. O produto não intermedeia nem copia o arquivo. |
| Dados guardados pelo produto | Endereço, início, fim, nome, tipo. |
| Formatos | Os formatos de áudio que o navegador do usuário reproduz. |
| Falhas | Endereço fora do ar, arquivo que o servidor de origem não permite tocar em outro site, formato não suportado: o produto informa e oferece abrir o link em outra aba (FR-5.6). |
| Responsabilidade | O conteúdo do link é de quem o hospeda. O produto distribui apenas o endereço, inclusive nas publicações da galeria. |

O produto não verifica o que há no endereço no momento em que o usuário o informa. Esse ponto está em aberto (Q-10).

## INT-4. Microfone do dispositivo

**Propósito.** Afinador e gravador.

| Aspecto | Descrição |
|---|---|
| Direção | Entrada de áudio do dispositivo para o produto, no próprio dispositivo. |
| Permissão | Pedida ao usuário na primeira vez que ele abre o afinador ou o gravador, depois de uma explicação (FR-11.1). |
| Destino do áudio | Afinador: analisado no dispositivo, nada é guardado. Gravador: guardado no dispositivo (INT-5). Em nenhum caso o áudio sai do dispositivo. |
| Falhas | Sem microfone, permissão negada, microfone em uso por outro programa (FR-11.6, FR-13.7). |

## INT-5. Armazenamento no dispositivo

**Propósito.** Guardar as gravações do usuário sem enviá-las.

| Aspecto | Descrição |
|---|---|
| Conteúdo | Gravações e seus dados (exercício, data, duração). |
| Limites | Depende do espaço que o navegador concede. O produto informa quando o espaço acaba e pede que o usuário apague gravações. |
| Perda | Limpar os dados do navegador apaga as gravações. O produto avisa disso (FR-13.8). |
| Outros dispositivos | Gravações não aparecem em outro dispositivo do mesmo usuário. |

## INT-6. Canal de denúncias

**Propósito.** Levar cada denúncia à equipe, que não tem tela dentro do produto.

| Aspecto | Descrição |
|---|---|
| Direção | Do produto para a equipe. |
| Dados enviados | Publicação (título e endereço), autor, motivo, comentário, denunciante, data. |
| Frequência | A cada denúncia. |
| Falhas | Se o envio falha, a denúncia fica guardada e o envio é tentado de novo até dar certo (NFR-2.5). O denunciante recebe a confirmação de qualquer forma. |

A forma concreta do canal está em aberto (Q-1).

## INT-7. Operação da equipe

**Propósito.** Permitir que a equipe carregue o conteúdo modelo e retire publicações, sem telas no produto.

| Operação | Descrição |
|---|---|
| Carregar e atualizar conteúdo | Exercícios modelo e planos prontos, em português e inglês (FR-16.5). |
| Retirar publicação | Muda o estado da publicação para "retirada pela equipe" (FR-17.6). |
| Restaurar publicação | Desfaz uma retirada feita por engano. |
| Consultar denúncias | Lista as denúncias de uma publicação. |

Toda operação da equipe fica registrada com quem fez, quando e sobre o quê (NFR-7.4). O acesso a essas operações é restrito a pessoas autorizadas (NFR-3.6).

## INT-8. Medição de uso

**Propósito.** Calcular as métricas de sucesso (M-1 a M-4).

| Aspecto | Descrição |
|---|---|
| Eventos | Conta criada, sessão concluída, andamento registrado, plano publicado, plano copiado, denúncia enviada. |
| Dados | Identificador do usuário, tipo do evento, data. Sem conteúdo dos exercícios. |
| Consentimento | Conforme a política de privacidade e a legislação aplicável (NFR-8). |
