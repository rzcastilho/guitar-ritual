# Modelo lógico de dados

Entidades, atributos e relacionamentos em nível lógico. Os tipos são descritivos (identificador, texto, número inteiro, data e hora, valor enumerado, endereço, lista). Nenhuma escolha de armazenamento está implícita.

## 1. Visão geral

```mermaid
erDiagram
    USUARIO ||--o{ EXERCICIO : possui
    USUARIO ||--o{ PLANO : possui
    USUARIO ||--o{ REGISTRO_DE_ANDAMENTO : faz
    USUARIO ||--o{ SESSAO_CONCLUIDA : conclui
    USUARIO ||--o{ DENUNCIA : envia
    EXERCICIO ||--o{ TRECHO_DE_VIDEO : tem
    EXERCICIO ||--o{ AUDIO : tem
    EXERCICIO ||--o| TABLATURA : tem
    EXERCICIO ||--o| DESENHO_DO_BRACO : tem
    EXERCICIO ||--o{ REGISTRO_DE_ANDAMENTO : recebe
    PLANO ||--o{ BLOCO : contem
    BLOCO }o--|| EXERCICIO : usa
    PLANO ||--o| PUBLICACAO : origina
    PUBLICACAO ||--o{ DENUNCIA : recebe
    PUBLICACAO ||--o{ PLANO : "é copiada como"
```

## 2. Entidades

### DM-1. Usuário

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Identificador | identificador | |
| Identidade no provedor | identificador externo | Quem a pessoa é no provedor de acesso. |
| Provedor | valor enumerado | Na primeira versão, um único valor. |
| Nome de exibição | texto | Vem do provedor; aparece nas publicações. |
| E-mail | texto | Vem do provedor; nunca é publicado. |
| Foto | endereço | Vem do provedor. |
| Idioma | valor enumerado | Português ou inglês. |
| Plano ativo | referência a Plano | Pode estar vazio. |
| Criado em | data e hora | |
| Último acesso | data e hora | |

### DM-2. Exercício

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Identificador | identificador | |
| Dono | referência a Usuário | Vazio para exercício modelo da equipe. |
| Origem | valor enumerado | Próprio, modelo da equipe, copiado de publicação. |
| Copiado de | referência a Publicação | Só quando a origem é cópia. |
| Nome | texto | Obrigatório. |
| Categoria | valor enumerado | Aquecimento, Técnica, Teoria, Repertório, Improviso, Ouvido. |
| Duração padrão | número inteiro de minutos | 5 a 120. |
| Andamento inicial padrão | número inteiro | 40 a 240. |
| Andamento alvo padrão | número inteiro | 40 a 240. |
| Instruções | texto livre | |
| Afinação | valor enumerado | Padrão, drop D, meio tom abaixo. Vale para tablatura e braço. |
| Criado em, alterado em | data e hora | |

Exercícios modelo têm nome e instruções em cada idioma suportado.

### DM-3. Trecho de vídeo

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Exercício | referência a Exercício | |
| Ordem | número inteiro | Posição na lista. |
| Vídeo | identificador externo | O vídeo na plataforma de vídeo. |
| Início | número de segundos | |
| Fim | número de segundos | Maior que o início. |
| Nome | texto | |
| Repetir | sim ou não | |

### DM-4. Áudio

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Exercício | referência a Exercício | |
| Ordem | número inteiro | |
| Endereço | endereço | Link para arquivo externo. O sistema não guarda o arquivo. |
| Início | número de segundos | Opcional. |
| Fim | número de segundos | Opcional; maior que o início. |
| Nome | texto | |
| Tipo | valor enumerado | Backing track, referência. |

### DM-5. Tablatura

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Exercício | referência a Exercício | No máximo uma por exercício. |
| Compasso | valor enumerado | 4/4, 3/4, 6/8. |
| Número de compassos | número inteiro | Mínimo 1. |
| Notas | lista | Cada nota: corda (1 a 6), posição na pauta, casa (0 a 24) ou abafada, técnica opcional (hammer-on, pull-off, slide, bend, vibrato). |

### DM-6. Desenho do braço

Guarda a configuração, não só o resultado, para que o editor possa restaurá-la (FR-7.23).

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Exercício | referência a Exercício | No máximo um por exercício. |
| Modo | valor enumerado | Escala, acorde, camadas, manual. |
| Tônica | valor enumerado | Uma das doze notas. |
| Escala | valor enumerado | Uma das doze escalas de FR-7.3. |
| Acorde | valor enumerado | Um dos dezesseis acordes de FR-7.4. |
| Tônica do acorde | valor enumerado | Só em camadas. |
| Intervalos extras | lista de intervalos | |
| Intervalos destacados | lista de intervalos | |
| Região | valor enumerado | Braço todo, faixa, CAGED, notas por corda. |
| Primeira e última casa | números inteiros | Só em faixa. 0 a 17. |
| Forma CAGED | valor enumerado | C, A, G, E, D. |
| Posição | número inteiro | Só em notas por corda. |
| Cordas usadas | lista de seis valores sim ou não | |
| Texto das notas | valor enumerado | Intervalo, nome da nota, nenhum. |
| Espelhado | sim ou não | |
| Marcas manuais | lista | Cada marca: corda, casa, tipo (nota, tônica, terça, quinta, sétima, destaque). |
| Nome do desenho manual | texto | |

### DM-7. Plano

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Identificador | identificador | |
| Dono | referência a Usuário | Vazio para plano pronto da equipe. |
| Nome | texto | |
| Origem | valor enumerado | Próprio, pronto da equipe, copiado de publicação. |
| Copiado de | referência a Publicação | |
| Criado em, alterado em | data e hora | |

### DM-8. Bloco

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Plano | referência a Plano | |
| Dia | valor enumerado | Segunda a domingo. |
| Ordem | número inteiro | Posição dentro do dia. |
| Exercício | referência a Exercício | |
| Duração | número inteiro de minutos | Começa igual ao padrão do exercício. |
| Andamento inicial, andamento alvo | números inteiros | Começam iguais aos padrões do exercício. |
| Ferramentas | conjunto de valores enumerados | Metrônomo, afinador, braço e escalas, gravador. |
| Notas | texto livre | Pessoais; não são publicadas. |

### DM-9. Estado da sessão do dia

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Usuário, data | referência, data | Um por usuário por dia. |
| Plano | referência a Plano | |
| Por bloco | lista | Tempo restante e estado (pendente, concluído). |

Descartado quando o dia termina.

### DM-10. Sessão concluída

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Usuário | referência a Usuário | |
| Data | data | No fuso do usuário. |
| Minutos | número inteiro | Soma das durações dos blocos concluídos. |
| Blocos | número inteiro | |
| Plano | referência a Plano | Pode apontar para um plano já excluído. |

### DM-11. Registro de andamento

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Usuário | referência a Usuário | |
| Exercício | referência a Exercício | |
| Nome do exercício no momento | texto | Preserva a leitura do histórico se o exercício for excluído. |
| Andamento | número inteiro | |
| Data e hora | data e hora | |

### DM-12. Publicação

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Identificador | identificador | |
| Plano de origem | referência a Plano | |
| Autor | referência a Usuário | Vazio para publicações da equipe. |
| Título, descrição | texto | |
| Nível | valor enumerado | Iniciante, intermediário, avançado. |
| Assuntos | lista de valores enumerados | Lista definida pelo produto. |
| Conteúdo publicado | retrato | Cópia do plano, dos blocos (sem notas) e dos exercícios no momento da publicação ou da última atualização. |
| Estado | valor enumerado | Publicada, retirada pelo autor, retirada pela equipe. |
| Publicada em, atualizada em | data e hora | |
| Número de cópias | número inteiro | |

### DM-13. Denúncia

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Publicação | referência a Publicação | |
| Denunciante | referência a Usuário | Uma denúncia por usuário por publicação. |
| Motivo | valor enumerado | Impróprio, direito autoral, link quebrado ou malicioso, outro. |
| Comentário | texto livre | Opcional. |
| Enviada em | data e hora | |
| Encaminhada | sim ou não | Se já chegou ao canal da equipe. |

### DM-14. Gravação

Existe apenas no dispositivo do usuário (FR-13.5). O sistema central não tem essa entidade.

| Atributo | Tipo lógico | Observações |
|---|---|---|
| Exercício | referência a Exercício | |
| Áudio | conteúdo de áudio | |
| Duração | número de segundos | |
| Gravada em | data e hora | |

## 3. Ciclos de vida

**Publicação**

```mermaid
stateDiagram-v2
    [*] --> Publicada: autor publica
    Publicada --> Publicada: autor atualiza
    Publicada --> RetiradaPeloAutor: autor retira
    RetiradaPeloAutor --> Publicada: autor publica de novo
    Publicada --> RetiradaPelaEquipe: equipe remove
    RetiradaPelaEquipe --> Publicada: autor altera o plano e publica de novo
```

**Bloco na sessão:** pendente, em andamento, concluído (diagrama em `02-user-journeys.md`, J-5).

## 4. Regras de integridade

| ID | Regra |
|---|---|
| DR-1 | Um usuário tem no máximo um plano ativo, e o plano ativo é dele. |
| DR-2 | Um bloco sempre aponta para um exercício do mesmo dono do plano ou para um exercício modelo. |
| DR-3 | Excluir um exercício remove os blocos que o usam (FR-2.9) e mantém os registros de andamento (FR-2.10). |
| DR-4 | Uma publicação é um retrato: editar o plano de origem não a altera até o autor atualizar (FR-15.12). |
| DR-5 | Copiar uma publicação cria exercícios e plano novos, do usuário que copia, sem vínculo de atualização com o original (FR-15.14). |
| DR-6 | Excluir a conta apaga usuário, exercícios, planos, blocos, registros, sessões e publicações, e mantém as cópias feitas por outros usuários (FR-1.11). |
| DR-7 | Notas de bloco, registros de andamento, sessões e e-mail nunca fazem parte de uma publicação. |
| DR-8 | Datas de sessão e o conceito de "hoje" usam o fuso do usuário; a semana começa na segunda-feira. |
