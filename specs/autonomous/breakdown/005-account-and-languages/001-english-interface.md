# 005-conta-e-idiomas / 001 — Interface em inglês

**Source:** [§ FR-18 Idioma](../../guitar-ritual/03-functional-requirements.md#fr-18-idioma), [§ NFR-6 Internacionalização](../../guitar-ritual/06-non-functional-requirements.md#nfr-6-internacionalização), [§ FR-16 Conteúdo da equipe](../../guitar-ritual/03-functional-requirements.md#fr-16-conteúdo-da-equipe), [§ 9 Idioma](../../guitar-ritual/08-edge-cases-and-error-handling.md#9-idioma), [§ 6 Restrições](../../guitar-ritual/00-overview.md#6-restrições)

**Prerequisites:** 001-mvp/001-esqueleto (catálogo de textos), 002-planos-prontos/002-galeria-de-planos-prontos.

## Prompt

> O Guitar Ritual passa a existir em português e em inglês, como exige a restrição de lançamento. No primeiro acesso, o idioma segue a preferência do navegador; se não for nenhum dos dois, usa inglês. O usuário troca o idioma no menu de conta e a escolha fica gravada na conta, valendo em qualquer dispositivo. Todo texto da interface existe nos dois idiomas, inclusive mensagens de erro, avisos e textos com plural e valores inseridos ("3 exercícios de 11" / "3 of 11 exercises"). Datas, horas e números seguem o formato do idioma. Nomes de escalas, acordes, categorias e dias da semana são traduzidos; nomes de notas em cifra (C, D, E...) e intervalos (1, ♭3, 5...) são iguais nos dois. O conteúdo da equipe (exercícios modelo e planos prontos) aparece no idioma da interface. O conteúdo criado por usuários aparece como foi escrito. A interface acomoda textos até 40% mais longos sem cortar nem sobrepor. Incluir um terceiro idioma não exige mudar o comportamento do produto, só fornecer os textos.
>
> Cenários: quando um navegador em espanhol abre o produto pela primeira vez, a interface aparece em inglês. Quando o usuário troca para inglês com o editor de exercício aberto, o que já digitou é preservado. Quando um exercício modelo ainda não tem tradução para inglês, aparece em português, sem deixar a tela vazia. Quando um usuário de língua inglesa abre um exercício escrito em português por ele mesmo, o texto continua em português.

## Scope boundary

Não inclui tradução de conteúdo criado por usuários.

## Open questions

- Se o lançamento público ocorrer antes desta onda, a restrição C-6 (dois idiomas desde o lançamento) não é atendida — ver README.
