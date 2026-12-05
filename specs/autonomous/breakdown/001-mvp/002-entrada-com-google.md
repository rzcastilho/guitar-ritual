# 001-mvp / 002 — Entrada com Google

**Source:** [§ FR-1 Acesso e conta](../../guitar-ritual/03-functional-requirements.md#fr-1-acesso-e-conta), [§ J-1 Primeiro acesso e entrada](../../guitar-ritual/02-user-journeys.md#j-1-primeiro-acesso-e-entrada), [§ J-11 Sair e encerrar a conta](../../guitar-ritual/02-user-journeys.md#j-11-sair-e-encerrar-a-conta), [§ INT-1 Provedor de identidade](../../guitar-ritual/05-integrations.md#int-1-provedor-de-identidade), [§ DM-1 Usuário](../../guitar-ritual/04-data-model.md#dm-1-usuário), [§ 1 Acesso](../../guitar-ritual/08-edge-cases-and-error-handling.md#1-acesso), [§ NFR-3 Segurança](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-segurança), [§ NFR-4 Privacidade](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacidade)

**Prerequisites:** 001-mvp/001-esqueleto.

## Prompt

> O guitarrista entra no Guitar Ritual com a conta Google, sem cadastro e sem senha, e todo o resto do produto passa a ser só para quem está conectado. A tela de entrada oferece um único botão "Entrar com Google", explica que o acesso é por conta de rede social (por enquanto só Google) e que o produto usa apenas nome, e-mail e foto. No primeiro acesso confirmado, o sistema cria a conta com esses três dados; nos seguintes, reconhece a conta pelo par provedor + identificador no provedor (não pelo e-mail) e atualiza nome e foto. Depois de entrar, a pessoa chega à tela que tentou abrir ou, sem destino, ao Plano. O e-mail nunca é mostrado a outros usuários.
>
> Todas as telas internas mostram no topo o menu de conta com foto e nome; aberto, mostra foto, nome, e-mail, o provedor e a ação "Sair", e fecha ao clicar de novo, ao clicar fora ou com Esc. "Sair" encerra a sessão de acesso neste dispositivo. A sessão de acesso expira após inatividade. A equipe é alertada quando falhas de entrada passam de um limite.
>
> Cenários: quando um visitante não conectado abre o endereço do Plano, vai para a tela de entrada com o aviso de área restrita e, depois de entrar, cai no Plano. Quando o usuário fecha a janela do Google antes de concluir, a tela mostra "Login cancelado", diz que nada foi alterado e o botão vira "Tentar de novo com Google". Quando o Google recusa ou está fora do ar, a tela mostra "Não foi possível entrar" e orienta verificar a conexão. Quando o navegador bloqueia a janela do provedor, a tela explica como permitir. Quando a sessão expira durante o uso, o usuário volta à entrada e, após entrar, à tela em que estava, com as alterações pendentes enviadas.

## Scope boundary

Não inclui excluir conta, exportar dados nem trocar idioma no menu de conta — ficam na onda 005-conta-e-idiomas.

## Open questions

- Como unir contas quando houver outros provedores, e o que fazer com quem perde a conta Google (Q-3).
- Idade mínima de uso (Q-12).
