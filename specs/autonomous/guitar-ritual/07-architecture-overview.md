# Visão geral da arquitetura lógica

Componentes e responsabilidades, sem escolha de tecnologia, de topologia ou de infraestrutura. A divisão abaixo descreve responsabilidades; não determina quantas partes implantáveis existem.

## 1. Princípio de divisão

O produto tem duas metades com exigências diferentes:

- **O que acontece no dispositivo do usuário e depende de tempo preciso ou de áudio local:** cronômetro, metrônomo, afinador, gravador, controle do player. Essas funções não podem depender de ida e volta à parte central para cada evento (NFR-9).
- **O que é dado durável e compartilhado:** contas, exercícios, planos, histórico, galeria, denúncias. Essas funções vivem na parte central e são a fonte da verdade.

## 2. Diagrama

```mermaid
flowchart LR
    subgraph DEV["Dispositivo do usuário"]
        UI[Interface]
        PR[Motor de prática]
        AL[Áudio local]
        GL[(Gravações locais)]
    end
    subgraph CEN["Parte central"]
        ID[Identidade e sessão de acesso]
        EX[Exercícios]
        PL[Planos]
        HS[Histórico e progresso]
        GA[Galeria]
        DN[Denúncias]
        CT[Conteúdo da equipe]
        MD[Medição de uso]
    end
    subgraph EXT["Externos"]
        PV[Provedor de identidade]
        VD[Plataforma de vídeo]
        AU[Hospedagens de áudio]
        EQ[Canal da equipe]
    end
    UI --> ID
    UI --> EX
    UI --> PL
    UI --> HS
    UI --> GA
    UI --> PR
    PR --> AL
    AL --> GL
    PR --> VD
    PR --> AU
    PR --> HS
    ID --> PV
    GA --> EX
    GA --> PL
    GA --> DN
    DN --> EQ
    CT --> EX
    CT --> GA
    EQ --> GA
    HS --> MD
    GA --> MD
    ID --> MD
```

## 3. Componentes no dispositivo

### Interface

Mostra as telas (Entrar, Plano, Sessão, Exercícios, Editor de exercício, Galeria, Progresso), nos dois idiomas, em qualquer largura. Aplica alterações na tela de imediato e as envia à parte central em segundo plano (NFR-1.3). Contém as regras de apresentação do braço e da tablatura: dado um desenho configurado, calcula as notas a mostrar.

### Motor de prática

Conduz a sessão: estado de cada bloco, cronômetro, avanço entre blocos, resumo. Controla o player de vídeo (início, fim, repetição, velocidade) e os áudios. Mantém o tempo correto mesmo com a aba em segundo plano (NFR-9.3). Envia à parte central apenas os fatos duráveis: bloco concluído, andamento registrado, sessão concluída, estado da sessão do dia.

### Áudio local

Gera o clique do metrônomo com precisão (NFR-9.1), analisa o som do microfone para o afinador (NFR-9.4) e captura as gravações. Nada do que entra pelo microfone é transmitido.

### Gravações locais

Guarda as gravações no dispositivo, associadas ao exercício (INT-5).

## 4. Componentes da parte central

| Componente | Responsabilidade | Dados que governa |
|---|---|---|
| Identidade e sessão de acesso | Conduz a entrada pelo provedor, cria e reconhece contas, mantém e encerra sessões de acesso, exclui contas. | Usuário |
| Exercícios | Cria, altera, exclui e lista exercícios com todo o seu material. Valida links de vídeo e de áudio no formato. | Exercício, trecho de vídeo, áudio, tablatura, desenho do braço |
| Planos | Mantém planos e blocos, a ordem dos blocos e o plano ativo. | Plano, bloco |
| Histórico e progresso | Recebe registros de andamento e sessões concluídas; guarda o estado da sessão do dia; calcula os números da tela Progresso. | Registro de andamento, sessão concluída, estado da sessão do dia |
| Galeria | Publica, atualiza e retira publicações; busca e filtra; faz a cópia completa para a conta de quem copia. | Publicação |
| Denúncias | Recebe denúncias, impede repetição, encaminha à equipe e garante a entrega. | Denúncia |
| Conteúdo da equipe | Recebe a carga de exercícios modelo e planos prontos; executa as operações da equipe sobre publicações; registra cada operação. | Conteúdo modelo, registro de operações |
| Medição de uso | Recebe eventos dos demais componentes e produz as métricas M-1 a M-4. | Eventos de uso |

## 5. Padrões de comunicação

| Interação | Padrão | Motivo |
|---|---|---|
| Interface com Exercícios, Planos, Galeria, Histórico | Pedido e resposta | O usuário espera o resultado da ação. |
| Gravação de alterações do plano e do editor | Pedido em segundo plano, com nova tentativa em caso de falha | A tela não espera a gravação (NFR-1.3). |
| Motor de prática com Histórico | Envio de fatos, com fila local e nova tentativa | A sessão não pode travar por falha de conexão (ver `08-edge-cases-and-error-handling.md`, seção 5). |
| Motor de prática com player de vídeo | Comandos e eventos no dispositivo | Controle de trecho, repetição e velocidade. |
| Denúncias com o canal da equipe | Assíncrono, com entrega garantida | Nenhuma denúncia se perde (NFR-2.5). |
| Componentes com Medição de uso | Assíncrono, por eventos | A medição nunca atrasa uma ação do usuário. |
| Cópia de publicação | Operação única, tudo ou nada | Um plano copiado pela metade seria inutilizável. |

## 6. Fronteiras de confiança

1. **Entre o dispositivo e a parte central.** Toda chamada é feita em nome de um usuário conectado; a parte central confere a quem pertence cada dado (NFR-3.3).
2. **Entre usuários, pela galeria.** O conteúdo de uma publicação foi escrito por outra pessoa e é tratado como não confiável na exibição (NFR-3.5).
3. **Entre o produto e os links externos.** Vídeos e áudios vêm de terceiros; o produto só guarda endereços e nunca executa conteúdo vindo deles.
4. **Entre usuários e a equipe.** As operações da equipe têm autorização separada (NFR-3.6).

## 7. Decisões deixadas para o projeto técnico

- Quantas partes implantáveis existem e como se comunicam.
- Como e onde os dados são guardados.
- Como o tempo preciso do metrônomo é obtido em cada navegador.
- Como a análise de afinação é feita.
- Qual é a forma concreta do canal da equipe e das operações de INT-7.
