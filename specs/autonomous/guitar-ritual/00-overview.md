# Guitar Ritual: visão geral

Macroespecificação de produto, independente de tecnologia. Fonte: o design das sete telas (Entrar, Entrar com erro, Plano, Sessão, Criar exercício, Lista de exercícios, Progresso) e as respostas da entrevista de 4 de dezembro de 2026.

## 1. Visão

O Guitar Ritual é o lugar onde o guitarrista organiza o que vai estudar, pratica com tudo o que precisa na mesma tela e vê se está evoluindo.

## 2. Problema

Quem estuda guitarra por conta própria espalha o estudo em vários lugares: o método em um livro ou vídeo, o metrônomo em um aplicativo, a tablatura em outro, as anotações de andamento em um caderno. Três coisas se perdem nesse arranjo:

1. **O plano.** Sem uma rotina escrita, o guitarrista toca o que já sabe e adia o que precisa trabalhar.
2. **O contexto na hora de praticar.** A cada exercício ele precisa reabrir o vídeo no ponto certo, achar a tablatura, ajustar o metrônomo e lembrar em que andamento parou.
3. **A noção de progresso.** Sem registro, não há como saber se o andamento limpo de um exercício subiu nas últimas semanas.

## 3. Público-alvo

- **Iniciantes.** Estão começando e não sabem montar uma rotina. Precisam de planos prontos e de instruções claras em cada exercício.
- **Autodidatas intermediários.** Já tocam, estudam com métodos, vídeos e livros, e querem transformar esse material em uma rotina semanal.
- **Avançados e profissionais.** Mantêm rotina técnica e repertório, com metas de andamento precisas e material próprio.
- **Quem compartilha.** Qualquer usuário pode publicar um plano na galeria pública para outros copiarem.

Detalhes em `01-personas-and-jobs.md`.

## 4. Escopo da primeira versão

### 4.1 Dentro do escopo

| Área | O que inclui |
|---|---|
| Acesso | Entrada obrigatória com conta de rede social; na primeira versão, apenas Google. |
| Exercícios | Biblioteca pessoal, exercícios modelo da equipe, criação e edição com instruções, trechos de vídeo, links de áudio, tablatura e desenho no braço. |
| Plano de estudos | Plano semanal em blocos, com duração, andamento inicial e alvo, ferramentas e notas por bloco. |
| Sessão de prática | Execução do plano do dia com cronômetro por bloco, material do exercício e ferramentas de apoio. |
| Ferramentas | Metrônomo, afinador pelo microfone, braço da guitarra, gravador de trechos. |
| Progresso | Registro de andamento limpo por exercício, minutos estudados, sessões concluídas. |
| Galeria pública | Publicar um plano, buscar planos de outros usuários, copiar um plano completo. |
| Planos prontos | Planos e exercícios modelo criados pela equipe. |
| Denúncia | Qualquer usuário denuncia um plano da galeria; a equipe trata fora do produto. |
| Idiomas | Português e inglês. |

### 4.2 Fora do escopo

- Envio de arquivos de áudio ou vídeo pelo usuário. Toda mídia de áudio e vídeo é um link para conteúdo externo.
- Cobrança, assinatura ou qualquer forma de pagamento.
- Papéis de administrador ou moderador dentro do produto.
- Relação professor e aluno (atribuir plano a outra pessoa, acompanhar o progresso de terceiros).
- Aplicativo instalado em celular. O produto é web responsivo.
- Uso sem conexão.
- Outros instrumentos, guitarras de sete ou oito cordas, afinações personalizadas.
- Notação rítmica na tablatura (duração de notas, pausas, quiálteras) e reprodução sonora da tablatura.
- Comentários, curtidas, seguidores ou mensagens entre usuários.
- Lembretes e notificações.

## 5. Métricas de sucesso

| ID | Sinal | Como se observa |
|---|---|---|
| M-1 | Constância de estudo | Número de sessões concluídas por usuário ativo por semana. |
| M-2 | Evolução de andamento | Variação entre o primeiro e o último andamento limpo registrado por exercício, em relação ao alvo. |
| M-3 | Retenção | Proporção de usuários que concluem ao menos uma sessão entre o 30º e o 37º dia após o cadastro. |
| M-4 | Crescimento de cadastros | Contas novas por mês. |

As metas numéricas de cada métrica ainda não foram definidas (ver `09-assumptions-and-open-questions.md`, Q-14).

## 6. Restrições

| ID | Restrição |
|---|---|
| C-1 | O acesso a qualquer funcionalidade exige que o usuário esteja conectado com uma conta de rede social. Na primeira versão o único provedor é o Google. Outros provedores entram depois. |
| C-2 | Os trechos de vídeo são vídeos do YouTube, reproduzidos em player incorporado. |
| C-3 | O produto não recebe nem armazena arquivos de áudio enviados pelo usuário. Áudios de apoio são links para arquivos externos. |
| C-4 | O produto é gratuito na primeira versão. |
| C-5 | O produto funciona em navegador, em computador, tablet e celular. |
| C-6 | A interface existe em português e em inglês desde o lançamento. |
| C-7 | A capacidade prevista para o primeiro ano é de até mil usuários. |
| C-8 | O produto é novo e independente; não se integra a nenhum sistema existente. |

## 7. Contexto

O Guitar Ritual nasce do zero. O design tomou como referência visual uma ferramenta anterior do mesmo autor, mas os dois produtos são separados e não compartilham dados, contas ou navegação.

## 8. Mapa dos arquivos

| Arquivo | Conteúdo |
|---|---|
| `01-personas-and-jobs.md` | Personas e o que cada uma quer resolver |
| `02-user-journeys.md` | Jornadas de ponta a ponta |
| `03-functional-requirements.md` | Requisitos funcionais numerados |
| `04-data-model.md` | Modelo lógico de dados |
| `05-integrations.md` | Sistemas externos |
| `06-non-functional-requirements.md` | Requisitos não funcionais |
| `07-architecture-overview.md` | Componentes lógicos |
| `08-edge-cases-and-error-handling.md` | Casos de borda e tratamento de erros |
| `09-assumptions-and-open-questions.md` | Premissas e questões em aberto |
| `10-glossary.md` | Glossário |
