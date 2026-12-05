# Personas e trabalhos a realizar

Todas as personas usam o mesmo produto, com as mesmas permissões. Não há perfis de acesso diferentes na primeira versão. As personas são descrições de uso, criadas para esta especificação a partir do público definido na entrevista; não vêm de pesquisa com usuários.

## 1. Personas primárias

### P-1. A iniciante

**Quem é.** Começou a tocar há menos de um ano. Aprende com vídeos gratuitos e não tem professor.

**Contexto.** Estuda de 15 a 30 minutos por dia, em horários irregulares, muitas vezes pelo celular apoiado na estante.

**O que quer.** Saber o que estudar hoje sem ter de decidir. Entender o que cada exercício desenvolve.

**O que a atrapalha.** Não conhece o vocabulário (CAGED, tríade, andamento alvo). Desiste quando a ferramenta exige muita configuração antes do primeiro uso.

**O que o produto precisa garantir.** Um caminho de entrada que não passa pela criação de exercícios: copiar um plano pronto da equipe e praticar no mesmo dia.

### P-2. O autodidata intermediário

**Quem é.** Toca há alguns anos. Estuda com um método (livro e vídeo), cursos gravados e transcrições.

**Contexto.** Sessões de 45 a 60 minutos, quatro a seis dias por semana, no computador.

**O que quer.** Transformar o material que já tem em uma rotina semanal com rotação de assuntos. Abrir cada vídeo exatamente no trecho que interessa. Subir o andamento com método.

**O que o atrapalha.** Perde tempo no início de cada exercício procurando o ponto do vídeo e o andamento em que parou.

**O que o produto precisa garantir.** Exercícios com trecho de vídeo, tablatura e desenho no braço; o metrônomo já posicionado no último andamento limpo.

É a persona que o design tomou como referência principal.

### P-3. A avançada ou profissional

**Quem é.** Toca profissionalmente ou estuda em nível avançado. Tem material próprio e metas de andamento exatas.

**Contexto.** Sessões longas, com vários blocos técnicos e de repertório. Usa afinações alternativas e canhotos existem nesse grupo como em qualquer outro.

**O que quer.** Controle fino: quais graus destacar no braço, compasso do metrônomo, velocidade do vídeo, gravação para ouvir depois.

**O que a atrapalha.** Ferramentas que simplificam demais e não deixam configurar.

**O que o produto precisa garantir.** Configuração completa do braço e da tablatura, sem obrigar quem não precisa a passar por ela.

### P-4. Quem compartilha

**Quem é.** Qualquer uma das personas acima no momento em que publica um plano na galeria. Pode ser um autodidata orgulhoso da própria rotina ou alguém que ensina informalmente.

**O que quer.** Publicar o plano com pouco esforço e saber que quem copiar recebe tudo: blocos, exercícios, vídeos, links de áudio, tablatura e braço.

**O que o produto precisa garantir.** Publicação em poucos passos, com aviso claro do que se torna público, e a possibilidade de retirar o plano da galeria.

## 2. Personas secundárias

### P-5. A equipe do produto

Não usa telas próprias dentro do produto na primeira versão. Atua em dois pontos:

- **Conteúdo.** Prepara os exercícios modelo e os planos prontos, carregados no produto por fora da interface do usuário.
- **Denúncias.** Recebe as denúncias de planos da galeria por um canal externo e remove o que for impróprio, também por fora da interface.

A ausência de telas para a equipe é uma decisão da entrevista e está registrada como risco em `09-assumptions-and-open-questions.md` (Q-1).

## 3. Trabalhos a realizar

Prioridade: **A** indispensável na primeira versão, **B** importante, **C** desejável.

| ID | Quando... | quero... | para... | Personas | Prioridade |
|---|---|---|---|---|---|
| JTBD-1 | sento para estudar | saber o que praticar hoje e por quanto tempo | não gastar o tempo de estudo decidindo | todas | A |
| JTBD-2 | começo um exercício | ter vídeo, tablatura, braço e metrônomo prontos na mesma tela | praticar em vez de procurar material | P-2, P-3 | A |
| JTBD-3 | consigo tocar limpo em um andamento | registrar esse andamento | começar do ponto certo na próxima vez e ver a evolução | P-2, P-3 | A |
| JTBD-4 | planejo a semana | distribuir exercícios pelos dias com duração definida | equilibrar técnica, teoria e repertório | P-2, P-3 | A |
| JTBD-5 | não sei montar uma rotina | começar por um plano pronto | praticar já no primeiro dia | P-1 | A |
| JTBD-6 | encontro um trecho útil em um vídeo | guardar o intervalo exato dentro de um exercício | voltar a ele sem procurar | P-2, P-3 | A |
| JTBD-7 | estudo uma escala ou arpejo | ver no braço as notas, com os graus que importam destacados | entender o desenho, não só decorar | todas | B |
| JTBD-8 | termino a semana | ver quanto estudei e o que evoluiu | manter a motivação e ajustar o plano | todas | B |
| JTBD-9 | tenho um plano que funciona | publicá-lo para outras pessoas | ajudar quem estuda o mesmo assunto | P-4 | B |
| JTBD-10 | procuro uma rotina nova | achar e copiar o plano de outra pessoa | não partir do zero | P-1, P-2 | B |
| JTBD-11 | toco um trecho | gravar e ouvir | perceber erros que não noto enquanto toco | P-3 | C |
| JTBD-12 | pego a guitarra | afinar sem sair da tela | começar o estudo afinado | todas | C |

## 4. Usuários de borda

| Caso | O que muda |
|---|---|
| Canhotos | O desenho do braço pode ser espelhado por exercício (FR-7.19). |
| Uso em celular | Todas as telas funcionam em largura estreita; tabelas largas rolam dentro de uma caixa (NFR-5.6). |
| Uso só com teclado ou com leitor de tela | Todos os controles são alcançáveis por teclado e têm nome acessível (NFR-5.1 a NFR-5.4). |
| Baixa visão e daltonismo | Graus destacados no braço nunca dependem só de cor: há texto dentro da nota e legenda (NFR-5.5). |
| Uso ocasional | Quem volta depois de semanas encontra o plano, os exercícios e o histórico como deixou. |
| Usuário intensivo | Dezenas de exercícios e vários planos; a biblioteca tem busca e filtro (FR-2.4). |
| Sem microfone ou com permissão negada | Afinador e gravador explicam o motivo e o restante da sessão segue normal (FR-11.6, FR-13.7). |
