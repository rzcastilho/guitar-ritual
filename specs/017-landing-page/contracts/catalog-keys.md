# Contract: Catalog keys (`landing.*`)

**Feature**: `017-landing-page` | Implements FR-016, FR-011, FR-012, SC-007; research R-08.

Gettext domain `default`; ids added to `priv/gettext/default.pot` and translated in
`priv/gettext/pt_BR/LC_MESSAGES/default.po` and `priv/gettext/en/LC_MESSAGES/default.po`.
Design keys (`docs/system-design/strings.*.json`) are snake-cased; the design JSON files are
**not** edited (they keep the target copy for later waves).

Legend — **Source**: `design` = catalog value reused verbatim; `interim` = rewritten to drop an
unshipped capability (value below is normative); `new` = not in the design catalog.

## 1. Top bar, footer, landmarks

| Gettext id | Design key | Source | pt_BR | en |
|---|---|---|---|---|
| `page_title.landing` | — | new | Guitar Ritual — seu estudo de guitarra, um bloco por vez | Guitar Ritual — your guitar practice, one block at a time |
| `landing.nav.label` | `landing.nav.label` | design | Nesta página | On this page |
| `landing.nav.features` | same | design | Recursos | Features |
| `landing.nav.how` | same | design | Como funciona | How it works |
| `landing.nav.faq` | same | design | Perguntas | Questions |
| `landing.sign_in` | `landing.signIn` | design | Entrar | Sign in |
| `landing.start_free` | `landing.startFree` | design | Começar grátis | Start free |
| `landing.footer.label` | same | design | Rodapé | Footer |

Footer links reuse the existing `login.terms` / `login.privacy` ids; the lockup reuses `app.name`.
Not added: `landing.nav.plans`, `landing.footer.language` (no ready-made plans section, no
language switch — FR-003, FR-017).

## 2. Hero

| Gettext id | Source | pt_BR | en |
|---|---|---|---|
| `landing.hero.badge` | interim | Gratuito · no navegador · em português | Free · in the browser · in Portuguese |
| `landing.hero.title` | design (placeholder renamed to `%{ritual}`) | Seu estudo de guitarra vira %{ritual}, um bloco por vez. | Your guitar practice becomes a %{ritual}, one block at a time. |
| `landing.hero.title_highlight` | design | ritual | ritual |
| `landing.hero.text` | interim | Monte o plano da semana, pratique com cronômetro, metrônomo e trechos de vídeo na mesma tela, e registre o andamento limpo de cada exercício. | Build your week, practice with timer, metronome and video clips on one screen, and log the clean tempo of each exercise. |
| `landing.hero.cta` | design | Começar com Google | Start with Google |
| `landing.hero.secondary` | design | Ver como funciona | See how it works |
| `landing.hero.note` | design | Sem cartão e sem instalar nada. Você entra com a sua conta Google. | No card and nothing to install. You sign in with your Google account. |

## 3. Demo

| Gettext id | Source | pt_BR | en |
|---|---|---|---|
| `landing.demo.alt` | interim | Demonstração da tela de prática: lista de blocos da sessão, cronômetro do bloco atual e metrônomo | Demo of the practice screen: session block list, timer for the current block and metronome |
| `landing.demo.pause` | design | Pausar demonstração | Pause demo |
| `landing.demo.resume` | design | Retomar demonstração | Resume demo |
| `landing.demo.day` | new | Sessão de hoje | Today's session |
| `landing.demo.block.warmup` | new | Aquecimento cromático | Chromatic warm-up |
| `landing.demo.block.chords` | new | Troca de acordes | Chord changes |
| `landing.demo.block.riff` | new | Riff da semana | Riff of the week |
| `landing.demo.block.improv` | new | Improviso em lá menor | Improvising in A minor |
| `landing.demo.block_meta` | new | %{minutes} min · %{bpm} bpm | %{minutes} min · %{bpm} bpm |
| `landing.demo.timer_label` | new | Tempo do bloco | Block time |
| `landing.demo.timer_start` | new | 07:42 | 07:42 |
| `landing.demo.tempo` | new | 104 | 104 |
| `landing.demo.tempo_unit` | new | bpm | bpm |
| `landing.demo.beat` | new | %{n} | %{n} |

The demo's visible sample text is inside an `aria-hidden` subtree; it is still catalog text so the
coverage test (locale `xx`) applies without exceptions.

## 4. Facts

| Gettext id | Source | pt_BR | en |
|---|---|---|---|
| `landing.facts.label` | design | O que você recebe | What you get |
| `landing.facts.free.value` | design | R$ 0 | $0 |
| `landing.facts.free.label` | design | Gratuito, sem plano pago | Free, with no paid tier |
| `landing.facts.tools.value` | new | 3 | 3 |
| `landing.facts.tools.label` | interim | Ferramentas na tela de prática: cronômetro, metrônomo e trechos de vídeo | Tools on the practice screen: timer, metronome and video clips |
| `landing.facts.install.value` | new | 0 | 0 |
| `landing.facts.install.label` | design | Instalações: roda no navegador | Installs: it runs in the browser |
| `landing.facts.languages.value` | new | 1 | 1 |
| `landing.facts.languages.label` | interim | Idioma: português | Language: Portuguese |

Note: the `en` entries exist for catalog completeness (Principle V); the page is served in
`pt_BR` (FR-016), and the English page is out of scope (FR-017).

## 5. Features

| Gettext id | Source | pt_BR | en |
|---|---|---|---|
| `landing.features.eyebrow` | design | Recursos | Features |
| `landing.features.title` | design | Tudo o que você abre para estudar, em uma tela só. | Everything you open to practice, on a single screen. |
| `landing.features.text` | interim | Chega de alternar entre o vídeo, o metrônomo do celular e um caderno de anotações. | No more switching between the video, the metronome on your phone and a notebook. |
| `landing.features.plan.title` | design | Plano da semana | Weekly plan |
| `landing.features.plan.text` | design | Distribua blocos de exercício pelos dias, com duração, andamento inicial e alvo. A cor mostra a categoria e o nome confirma. | Spread exercise blocks across the days, with duration, starting tempo and target. Color shows the category and the name confirms it. |
| `landing.features.tools.title` | interim | Metrônomo e andamento limpo | Metronome and clean tempo |
| `landing.features.tools.text` | interim | O metrônomo parte do seu último andamento limpo. Ao fim do bloco, você anota o bpm em que saiu limpo. | The metronome starts from your last clean tempo. At the end of the block, you log the bpm you played cleanly. |
| `landing.features.video.title` | design | Vídeo no ponto certo | Video at the right spot |
| `landing.features.video.text` | interim | Cole um link do YouTube, marque início e fim, e o trecho toca em repetição dentro da sessão. Assim você estuda só a parte que importa. | Paste a YouTube link, mark start and end, and the clip loops inside the session. That way you practice only the part that matters. |

`landing.features.text` drops "o PDF da tablatura" (tablature is unshipped). Not added:
`landing.features.{tab,fretboard,progress,recorder}.*`.

## 6. How it works

| Gettext id | Source | pt_BR | en |
|---|---|---|---|
| `landing.how.eyebrow` | design | Como funciona | How it works |
| `landing.how.title` | design | Três passos, repetidos todo dia. | Three steps, repeated every day. |
| `landing.how.step1.title` | design | Monte a semana | Build your week |
| `landing.how.step1.text` | interim | Escolha exercícios da biblioteca ou crie os seus, e distribua pelos dias com duração e andamento alvo. | Pick exercises from the library or create your own, and spread them across the days with duration and target tempo. |
| `landing.how.step2.title` | design | Pratique o bloco de hoje | Practice today's block |
| `landing.how.step2.text` | design | A sessão abre com o cronômetro, o material do exercício e as ferramentas que você escolheu para cada bloco. | The session opens with the timer, the exercise material and the tools you chose for each block. |
| `landing.how.step3.title` | design | Registre o andamento limpo | Log your clean tempo |
| `landing.how.step3.text` | design | Ao fim do bloco, anote o bpm em que saiu limpo. Amanhã o metrônomo começa dali. | At the end of the block, note the bpm you played cleanly. Tomorrow the metronome starts from there. |

Step numerals (`1`, `2`, `3`) are produced by the ordered list (CSS counter in `::before`,
decorative, not text nodes), so they need no catalog entry.

## 7. Questions

| Gettext id | Source | pt_BR | en |
|---|---|---|---|
| `landing.faq.title` | design | Perguntas frequentes | Frequently asked questions |
| `landing.faq.free.q` / `.a` | design | É gratuito mesmo? / Sim. O Guitar Ritual é gratuito e não tem plano pago. | Is it really free? / Yes. Guitar Ritual is free and has no paid tier. |
| `landing.faq.install.q` / `.a` | design | Preciso instalar alguma coisa? / Não. Ele roda no navegador do computador, do tablet ou do celular. | Do I need to install anything? / No. It runs in the browser on a computer, tablet or phone. |
| `landing.faq.google.q` / `.a` | design | (catalog value, unchanged) | (catalog value, unchanged) |
| `landing.faq.upload.q` | design | Posso enviar meus arquivos de áudio e vídeo? | Can I upload my own audio and video files? |
| `landing.faq.upload.a` | interim | Não há envio de arquivos. Vídeos entram por link do YouTube. | There is no file upload. Videos come in as YouTube links. |

Not added: `landing.faq.recordings.*`, `landing.faq.beginners.*`.

## 8. Closing call

| Gettext id | Source | pt_BR | en |
|---|---|---|---|
| `landing.cta.title` | design | Vinte minutos hoje valem mais que duas horas no domingo. | Twenty minutes today beat two hours on Sunday. |
| `landing.cta.text` | design | Monte a primeira semana em poucos minutos e comece o bloco de hoje. | Build your first week in a few minutes and start today's block. |
| `landing.cta.action` | new (reuses hero copy) | Começar com Google | Start with Google |

## 9. Forbidden terms (checked on the rendered page in pt_BR and en)

`inglês`, `English`, `afinador`, `tuner`, `tablatura`, `tablature`, `braço`, `fretboard`,
`gravador`, `gravaç`, `recorder`, `recording`, `galeria`, `gallery`, `gráfico`, `chart`,
`plano pronto`, `planos prontos`, `ready-made`; plus no testimonial, rating or user-count text.
(`Português` as a footer language label is not rendered at all.)
