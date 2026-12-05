# 001-mvp / 001 — Esqueleto navegável

**Source:** [§ 6 Restrições](../../guitar-ritual/00-overview.md#6-restrições), [§ NFR-1 Desempenho](../../guitar-ritual/06-non-functional-requirements.md#nfr-1-desempenho), [§ NFR-2 Escala e disponibilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-2-escala-e-disponibilidade), [§ NFR-3 Segurança](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-segurança), [§ NFR-5 Acessibilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-5-acessibilidade), [§ NFR-7 Observabilidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-7-observabilidade), [§ NFR-8 Conformidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-8-conformidade), [§ 5 Conexão](../../guitar-ritual/08-edge-cases-and-error-handling.md#5-conexão)

**Prerequisites:** None — first slice of the MVP.

## Prompt

> Quero o esqueleto do Guitar Ritual publicado e acessível pela internet: um produto web, gratuito, que funciona em navegador de computador, tablet e celular, de 320 a 1920 pontos de largura. Ao abrir o endereço, a pessoa vê a tela de entrada com uma apresentação curta do produto ("o lugar onde o guitarrista organiza o que vai estudar, pratica com tudo o que precisa na mesma tela e vê se está evoluindo") e links funcionando para os termos de uso e a política de privacidade, que precisam estar acessíveis antes do primeiro acesso. Atrás dela existe a moldura das telas internas: um menu principal com os destinos Plano, Praticar e Exercícios (Galeria e Progresso entram em ondas futuras), cada um levando a uma tela provisória, com o destino atual destacado.
>
> Este é o ponto de partida técnico: toda comunicação é cifrada, há uma verificação de saúde que a equipe consulta, cópia de segurança diária dos dados com recuperação testada e registro de erros que impedem ações do usuário, com contexto suficiente para reproduzi-los e sem dados pessoais além do identificador do usuário. Todo texto da interface vem de um catálogo de textos (hoje só em português), para que incluir outro idioma depois seja apenas fornecer textos. A base de acessibilidade já vale: foco visível, navegação por teclado, contraste mínimo de 4,5:1, alvos de toque de 44 pontos e respeito à preferência por movimento reduzido.
>
> Cenários: quando alguém abre o produto sem conexão, o produto informa que não pode abrir sem internet (uso sem conexão está fora do escopo). Quando a tela de entrada é aberta em um celular de 320 pontos, nada é cortado nem sobreposto. Quando a equipe consulta a verificação de saúde, recebe resposta de que o produto está no ar. Quando um usuário navega só com teclado, alcança os links de termos e privacidade.

## Scope boundary

Não inclui a entrada com Google nem qualquer dado de usuário — isso é 001-mvp/002-entrada-com-google.

## Open questions

- Textos dos termos de uso e da política de privacidade ainda não existem (Q-2); o esqueleto pode publicar versões provisórias.
- Metas de desempenho e disponibilidade (2 s, 99,5%) são propostas não confirmadas (Q-15).
