# 001-mvp / 003 — Biblioteca de exercícios

**Source:** [§ FR-2 Biblioteca de exercícios](../../guitar-ritual/03-functional-requirements.md#fr-2-biblioteca-de-exercícios), [§ FR-3 Editor de exercício: informações gerais](../../guitar-ritual/03-functional-requirements.md#fr-3-editor-de-exercício-informações-gerais), [§ J-3 Criar um exercício completo](../../guitar-ritual/02-user-journeys.md#j-3-criar-um-exercício-completo), [§ DM-2 Exercício](../../guitar-ritual/04-data-model.md#dm-2-exercício), [§ 2 Exercícios](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercícios)

**Prerequisites:** 001-mvp/002-entrada-com-google.

## Prompt

> O guitarrista mantém uma biblioteca pessoal de exercícios, a unidade de estudo que depois vai para o plano. No menu Exercícios, ele vê a lista dos seus exercícios; cada item mostra nome, categoria, duração padrão, andamento inicial e alvo, e um resumo do material anexado ou "Só instruções". As categorias são fixas — Aquecimento, Técnica, Teoria, Repertório, Improviso, Ouvido — e cada uma tem cor própria, sempre acompanhada do nome. Ele busca por nome enquanto digita e filtra por categoria; a lista informa quantos está mostrando do total (por exemplo "3 exercícios de 11").
>
> "Novo exercício" abre o editor vazio; acionar um exercício seu abre o editor com os dados. O exercício tem nome obrigatório, exatamente uma categoria, duração padrão de 5 a 120 minutos em passos de 5, andamento inicial e alvo de 40 a 240 bpm e um texto livre de instruções e pontos de atenção. Todo material (vídeo, áudio, tablatura, braço) é opcional; um exercício só com nome e instruções é válido. Um painel lateral de resumo mostra como o exercício aparece no plano e que material tem. "Salvar" grava, confirma e oferece voltar à lista. Nomes repetidos são permitidos, com aviso. Excluir exige dois passos: "Excluir" e confirmar. A biblioteca suporta ao menos 500 exercícios por usuário.
>
> Cenários: quando o usuário salva sem nome, o sistema recusa com mensagem junto ao campo. Quando tenta sair do editor com alterações não salvas, o sistema pede confirmação. Quando a busca não encontra nada, a lista orienta a limpar o filtro ou criar um exercício. Quando o salvamento falha, o editor mantém tudo o que foi digitado e permite tentar de novo; se o mesmo exercício foi salvo em outra aba, a aba desatualizada é avisada e escolhe recarregar ou sobrescrever.

## Scope boundary

Não inclui exercícios modelo e "Personalizar" (001-mvp/009), a regra de exclusão de exercício em uso no plano (001-mvp/005) nem material além de trechos de vídeo (001-mvp/004 e onda 003).
