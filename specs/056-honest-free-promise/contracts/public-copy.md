# Contract: Public price copy (landing, terms, privacy)

The user-facing interface of this feature is the rendered public pages. This contract fixes the
exact strings, where they render, and what must never render. Tests assert against it.

## 1. Changed and added strings

| msgid | en | pt_BR | Rendered at |
|---|---|---|---|
| `landing.facts.free.label` | Free to start | Gratuito para começar | `#landing-facts`, label of the free fact (value stays `$0` / `R$ 0`) |
| `landing.faq.free.a` | Yes. Planning, practicing with the timer, metronome and tuner, logging tempos and copying plans are free. Optional paid features may come later. | Sim. Planejar, praticar com cronômetro, metrônomo e afinador, registrar andamentos e copiar planos é gratuito. Recursos pagos opcionais podem vir depois. | answer inside `details#landing-q-free` |
| `terms.paid_features` | Fretmonk may offer optional paid features. Nobody is charged without choosing to buy, and we tell you before a feature you already use becomes paid. | O Fretmonk pode oferecer recursos pagos opcionais. Ninguém é cobrado sem escolher comprar, e avisamos antes que um recurso que você já usa passe a ser pago. | `p#terms-paid-features`, the next sibling of the `terms.body` paragraph inside `article.prose-page` on `/terms` and `/pt-BR/terms` |

## 2. Strings that stay unchanged

| msgid | en | pt_BR |
|---|---|---|
| `landing.facts.free.value` | $0 | R$ 0 |
| `landing.hero.badge` | Free · in the browser · in Portuguese and English | Gratuito · no navegador · em português e inglês |
| `landing.start_free` | Start free | Começar grátis |
| `landing.faq.free.q` | Is it really free? | É gratuito mesmo? |
| `terms.provisional_notice`, `terms.body`, `privacy.*`, `meta.description.*`, `landing.hero.note` | current text | current text |

## 3. Terms page structure

```text
article.prose-page
├── a#back-link
├── h1                      terms.heading
├── div[role=note] > #provisional-notice
├── p                       terms.body              (unchanged)
└── p#terms-paid-features   terms.paid_features     (new)
```

Same markup for visitors and signed-in users; no new heading or component.

## 4. Forbidden content

Checked on `/`, `/pt-BR`, `/terms`, `/pt-BR/terms`, `/privacy`, `/pt-BR/privacy`, against the
visible body text and the `content` of `meta[name=description]` and the `og:` / `twitter:`
description tags; case-insensitive.

- Retired claim: `no paid tier`, `free forever`, `forever free`, `always free`, `sem plano pago`,
  `não tem plano pago`, `gratuito para sempre`, `grátis para sempre`, `sempre gratuito`,
  `sempre grátis`.
- Price: any currency amount (`$`, `R$`, `US$`, `€` followed by a digit) other than `$0` and `R$ 0`.
- Billing period: `per month`, `/month`, `per year`, `por mês`, `mensal`, `anual`.
- Purchase path: any `a` or `button` whose text or accessible name contains `pricing`, `upgrade`,
  `buy`, `subscribe`, `preços`, `assinar` or `comprar`; any `href` containing `pricing`, `upgrade`
  or `checkout`.
- Tier name: the whole word `Pro` (case-sensitive) in visible text or descriptions.
