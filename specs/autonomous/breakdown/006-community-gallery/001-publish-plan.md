# 006-galeria-comunitaria / 001 — Publicar plano na galeria

**Source:** [§ FR-15 Galeria pública — Publicar](../../guitar-ritual/03-functional-requirements.md#publicar), [§ J-7 Publicar um plano na galeria](../../guitar-ritual/02-user-journeys.md#j-7-publicar-um-plano-na-galeria), [§ P-4 Quem compartilha](../../guitar-ritual/01-personas-and-jobs.md#p-4-quem-compartilha), [§ DM-12 Publicação](../../guitar-ritual/04-data-model.md#dm-12-publicação), [§ 4 Regras de integridade](../../guitar-ritual/04-data-model.md#4-regras-de-integridade), [§ NFR-3 Segurança](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-segurança), [§ NFR-4 Privacidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacidade)

**Prerequisites:** 002-planos-prontos/003-copiar-plano, 005-conta-e-idiomas/003-excluir-conta. A onda 006 só vai ao público inteira, com a moderação (006/004) pronta.

## Prompt

> Quem tem um plano que funciona quer publicá-lo para ajudar quem estuda o mesmo assunto, com pouco esforço. Na tela Plano, "Publicar na galeria" pede título, descrição, nível (iniciante, intermediário, avançado) e assuntos de uma lista definida pelo produto. Antes de confirmar, o sistema mostra exatamente o que se torna público: a semana com seus blocos, os exercícios completos (instruções, links de vídeo e de áudio, tablatura, braço) e o nome de exibição do autor (o nome do Google). Notas dos blocos, histórico de andamento, gravações e e-mail nunca são publicados. Confirmada, a publicação aparece na galeria para todos os usuários conectados, ao lado dos planos da equipe, com filtro que separa planos da equipe de planos de usuários. A publicação é um retrato do plano naquele momento. Na galeria, os próprios planos do usuário aparecem identificados como seus. Todo texto e endereço publicado é tratado como não confiável e exibido como texto simples. O produto limita a frequência de publicações por usuário. Quem copia um plano publicado usa o fluxo de cópia já existente.
>
> Cenários: quando o plano não tem nenhum bloco, "Publicar" fica indisponível com a explicação. Quando o usuário confirma, outro usuário encontra o plano buscando pelo título e vê "4 dias · 180 min por semana" e o nome do autor, sem o e-mail. Quando a descrição contém marcação ou script, aparece como texto literal. Quando o autor exclui a conta, suas publicações saem da galeria e as cópias já feitas permanecem.

## Scope boundary

Não inclui atualizar ou retirar a publicação (006-galeria-comunitaria/002) nem denúncias (006-galeria-comunitaria/003).

## Open questions

- Lista de assuntos (Q-5); limites por usuário de publicações (Q-4).
- Termos de uso precisam definir o que não pode ser publicado (Q-2).
