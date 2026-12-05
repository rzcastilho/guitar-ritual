# Jornadas do usuário

Cada jornada lista os passos principais, os pontos de decisão e os caminhos alternativos. Os identificadores entre parênteses apontam para `03-functional-requirements.md`.

## J-1. Primeiro acesso e entrada

**Persona:** todas. **Gatilho:** o usuário abre qualquer endereço do produto sem estar conectado.

1. O sistema mostra a tela de entrada com uma apresentação curta do produto e o botão "Entrar com Google" (FR-1.1).
2. Se o usuário chegou por um endereço interno, a tela avisa que a área é só para quem está conectado (FR-1.3).
3. O usuário aciona o botão. O provedor pede a confirmação da conta.
4. O provedor confirma a identidade. O sistema cria a conta no primeiro acesso, com nome, e-mail e foto (FR-1.5).
5. O sistema leva o usuário ao destino: o endereço que ele tentou abrir ou, se não houver, o Plano (FR-1.6).

**Caminhos alternativos**

- **4a. O usuário fecha a janela do provedor.** A tela de entrada mostra "Login cancelado" e o botão passa a "Tentar de novo com Google" (FR-1.7).
- **4b. O provedor não confirma o acesso.** A tela mostra "Não foi possível entrar" com orientação para tentar de novo (FR-1.8).
- **5a. Primeiro acesso sem nenhum plano.** O Plano mostra o estado vazio com dois caminhos: começar por um plano pronto ou montar do zero (FR-8.2).

```mermaid
flowchart TD
    A[Abre o produto] --> B{Conectado?}
    B -- sim --> F[Destino pedido ou Plano]
    B -- não --> C[Tela de entrada]
    C --> D[Entrar com Google]
    D --> E{Resultado}
    E -- confirmado --> F
    E -- cancelado --> C1[Aviso: login cancelado] --> C
    E -- falhou --> C2[Aviso: não foi possível entrar] --> C
```

## J-2. Começar por um plano pronto

**Persona:** P-1. **Gatilho:** a usuária não tem plano ou quer trocar de rotina.

1. A usuária abre a galeria e escolhe a aba de planos da equipe (FR-16.2).
2. Filtra por nível e lê a descrição: dias por semana, minutos por dia, assuntos (FR-15.5, FR-15.6).
3. Abre um plano e vê a semana completa, bloco a bloco, sem poder editar (FR-15.7).
4. Aciona "Copiar para minha conta". O sistema copia o plano e todos os exercícios usados (FR-15.9).
5. O sistema pergunta se o plano copiado passa a ser o plano ativo (FR-15.11).
6. A usuária confirma e segue para "Praticar hoje".

**Caminhos alternativos**

- **4a. Ela já tem um exercício com o mesmo nome.** O sistema mantém os dois e diferencia o copiado pelo nome (FR-15.10).
- **5a. Ela não quer trocar de plano agora.** O plano copiado fica guardado na lista de planos, inativo (FR-8.4).

## J-3. Criar um exercício completo

**Persona:** P-2, P-3. **Gatilho:** o usuário quer transformar um trecho de material em exercício.

1. Na lista de exercícios, aciona "Novo exercício" (FR-2.6).
2. Preenche nome, categoria, duração padrão, andamento inicial e alvo, e instruções (FR-3.1 a FR-3.5).
3. Cola o link de um vídeo do YouTube, informa início, fim e nome do trecho, e adiciona. Repete para outros trechos (FR-4.1 a FR-4.6).
4. Informa o link de um áudio de apoio, com início e fim opcionais, e escolhe o tipo: backing track ou referência (FR-5.1 a FR-5.5).
5. Escreve a tablatura: escolhe compasso e afinação, clica na corda e na posição, digita a casa, marca técnicas (FR-6.1 a FR-6.12).
6. Configura o braço: escolhe escala, acorde ou os dois; tônica; graus a destacar; região do braço (FR-7.1 a FR-7.20).
7. Confere o resumo lateral, que mostra como o exercício aparece no plano e que material tem (FR-3.7).
8. Salva. O exercício entra na biblioteca (FR-3.8).

**Caminhos alternativos**

- **3a. Link não reconhecido, tempos inválidos ou fim antes do início.** O formulário mostra a mensagem específica e não adiciona o trecho (FR-4.3).
- **8a. Nome vazio.** O sistema pede o nome e não salva (FR-3.9).
- **8b. O usuário sai sem salvar.** O sistema avisa que há alterações não salvas (FR-3.10).
- **Qualquer passo de 3 a 6 é opcional.** Um exercício só com nome e instruções é válido (FR-3.6).

## J-4. Montar o plano da semana

**Persona:** P-2, P-3. **Gatilho:** início de um ciclo de estudo.

1. O usuário abre o Plano. A semana aparece de segunda a domingo, com o dia de hoje marcado (FR-8.5, FR-8.6).
2. Seleciona um dia. Busca ou filtra a biblioteca e aciona um exercício; o sistema cria um bloco no fim desse dia (FR-8.8, FR-8.9).
3. Seleciona o bloco e ajusta duração, andamento inicial e alvo; liga as ferramentas que quer ver na prática; escreve notas (FR-8.11 a FR-8.14).
4. Reordena blocos, move para outro dia, duplica ou remove (FR-8.15 a FR-8.18).
5. Acompanha o total da semana e de cada dia enquanto monta (FR-8.7).
6. Dias sem blocos aparecem como descanso (FR-8.19).

**Ponto de decisão:** os valores do bloco começam iguais aos padrões do exercício. Alterar no bloco não muda o exercício nem os outros blocos (FR-8.12).

## J-5. Praticar a sessão do dia

**Persona:** todas. **Gatilho:** "Praticar hoje" no Plano ou "Praticar" no menu.

1. O sistema monta a sessão com os blocos do dia atual, na ordem do plano, e mostra blocos, minutos e progresso (FR-9.1, FR-9.2).
2. O primeiro bloco pendente fica em foco: categoria, nome, instruções, notas do bloco e cronômetro com a duração do bloco (FR-9.4, FR-9.5).
3. O usuário consulta o material: tablatura, trecho de vídeo no player incorporado, áudio de apoio (FR-9.10 a FR-9.16).
4. Liga o metrônomo, que já está no último andamento limpo registrado para o exercício (FR-10.2).
5. Inicia o cronômetro e pratica. Pode pausar e retomar (FR-9.6).
6. Ao tocar limpo, registra o andamento atual (FR-14.1).
7. Quando o tempo acaba, o sistema avisa com som e mensagem (FR-9.8).
8. O usuário conclui o bloco. O sistema avança para o próximo pendente (FR-9.9).
9. Ao concluir o último bloco, o sistema mostra o resumo da sessão e grava a sessão como concluída (FR-9.18, FR-9.19).

**Caminhos alternativos**

- **1a. Hoje é dia de descanso.** O sistema informa e oferece praticar os blocos de outro dia (FR-9.3).
- **5a. O usuário quer mais tempo.** Reinicia o cronômetro do bloco (FR-9.7).
- **8a. Quer pular um bloco.** Vai para o seguinte sem concluir; o bloco fica pendente (FR-9.9).
- **9a. Sai antes de terminar.** O estado da sessão do dia fica guardado; ao voltar no mesmo dia, continua de onde parou (FR-9.20).

```mermaid
stateDiagram-v2
    [*] --> Pendente
    Pendente --> EmAndamento: usuário seleciona o bloco
    EmAndamento --> EmAndamento: iniciar, pausar, reiniciar cronômetro
    EmAndamento --> Pendente: usuário vai para outro bloco
    EmAndamento --> Concluido: concluir bloco
    Concluido --> EmAndamento: reiniciar cronômetro
    Concluido --> [*]
```

## J-6. Acompanhar o progresso

**Persona:** todas. **Gatilho:** fim de sessão ou consulta pelo menu.

1. O usuário abre Progresso (FR-14.5).
2. Vê minutos estudados na semana, sessões concluídas e andamentos registrados (FR-14.6).
3. Vê os minutos por dia, de segunda a domingo, com o dia atual destacado (FR-14.7).
4. Vê, por exercício, o primeiro e o último andamento limpo, o alvo e quanto falta (FR-14.8).
5. Decide ajustar o plano: sobe o alvo de um bloco ou troca o exercício.

**Caminho alternativo:** sem nenhuma sessão ou registro, a tela explica como os dados aparecem e leva à prática (FR-14.9).

## J-7. Publicar um plano na galeria

**Persona:** P-4. **Gatilho:** o usuário quer compartilhar um plano.

1. No Plano, aciona "Publicar na galeria" (FR-15.1).
2. Informa título, descrição, nível e assuntos (FR-15.2).
3. O sistema mostra o que se torna público: os blocos, os exercícios completos com links de vídeo e áudio, tablatura e braço, e o nome de exibição do autor. Notas pessoais dos blocos e o histórico de andamento não são publicados (FR-15.3).
4. O usuário confirma. O plano aparece na galeria (FR-15.4).

**Caminhos alternativos**

- **3a. O plano não tem nenhum bloco.** O sistema não permite publicar (FR-15.1).
- **Depois de publicado.** O autor pode atualizar a publicação com o estado atual do plano ou retirá-la da galeria (FR-15.12, FR-15.13).

## J-8. Encontrar e copiar um plano de outra pessoa

**Persona:** P-1, P-2. **Gatilho:** busca por uma rotina nova.

1. O usuário abre a galeria, busca por texto e filtra por nível e assunto (FR-15.5, FR-15.6).
2. Abre um plano para ver a semana e os exercícios, sem editar (FR-15.7).
3. Copia para a conta (FR-15.9). A cópia é independente do original (FR-15.14).
4. Decide se o plano copiado passa a ser o ativo (FR-15.11).

Continua em J-5.

## J-9. Denunciar um plano

**Persona:** todas. **Gatilho:** o usuário encontra na galeria um plano impróprio ou com links para conteúdo que não deveria ser distribuído.

1. Na página do plano, aciona "Denunciar" (FR-17.1).
2. Escolhe o motivo e pode escrever um comentário (FR-17.2).
3. O sistema confirma o recebimento e encaminha a denúncia à equipe por canal externo (FR-17.3, FR-17.4).
4. A equipe analisa e, se for o caso, remove o plano da galeria por fora do produto (FR-17.6).
5. O autor do plano removido vê, no próprio plano, que a publicação foi retirada pela equipe (FR-17.7).

## J-10. Usar afinador e gravador pela primeira vez

**Persona:** todas. **Gatilho:** o usuário abre o afinador ou o gravador em um bloco que tem essa ferramenta ligada.

1. O sistema explica por que precisa do microfone antes de pedir a permissão (FR-11.1).
2. O usuário concede. O afinador mostra a nota detectada e o desvio; o gravador fica pronto para gravar (FR-11.2, FR-13.1).
3. No gravador, o usuário grava um trecho, ouve e decide manter ou descartar (FR-13.2 a FR-13.4).

**Caminho alternativo:** permissão negada ou sem microfone. A ferramenta mostra o motivo e como resolver; o resto da sessão não é afetado (FR-11.6, FR-13.7).

## J-11. Sair e encerrar a conta

1. O usuário abre o menu de conta, que mostra foto, nome e e-mail, e aciona "Sair". O sistema encerra a sessão de acesso e volta à tela de entrada (FR-1.9, FR-1.10).
2. Para encerrar a conta, aciona "Excluir conta" no menu, lê o que será apagado e confirma (FR-1.11).
