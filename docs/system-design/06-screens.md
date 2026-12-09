# Screens

The documents `01` to `05` define the parts. This one shows how the parts are put together: one picture and one source file per screen. When a document and a screen disagree, the screen source is the reference for layout and the documents are the reference for rules and names.

## 1. How to use this folder

- **`screens/*.png`** are pictures of each screen at 1440 wide, full height, dark theme, Portuguese copy. Use them to see the target and to compare a build against it.
- **`screens/source/*.dc.html`** are the design sources. Each file is plain HTML with inline styles followed by a script that supplies the data. Every measure, color, order and nesting can be read from them directly.
- The sources are not standalone pages. They use `{{name}}` placeholders, `<sc-for>` (repeat) and `<sc-if>` (condition) tags that only the design tool's runtime resolves, so they do not open correctly in a browser. Read them as specifications; do not copy them as templates.
- The values in the sources are raw (`#1c1d27`, `14px`). When building, replace each with its token from `tokens.json`; `01-foundations.md` has the mapping.
- `screens/source/canvas.json` is the design canvas index: board titles and their positions.

## 2. Screens

Routes marked "Exists" were read from the application router on December 8, 2026. The others are suggestions.

| Screen | Picture | Source | Route | Status in the app | Documented in |
|---|---|---|---|---|---|
| Landing page | [`landing.png`](screens/landing.png) | [`Landing.dc.html`](screens/source/Landing.dc.html) | `/` when signed out | Built at `/`; signed-in visitors go to `/plan`. Adds landing-only tokens `color.bg.band` and `color.bg.surface-tint`. | 03 §25 |
| Sign in | [`sign-in.png`](screens/sign-in.png) | [`Login.dc.html`](screens/source/Login.dc.html) | `/sign-in` | Exists. | 03 §19 |
| Sign in, not completed | [`sign-in-error.png`](screens/sign-in-error.png) | [`LoginErro.dc.html`](screens/source/LoginErro.dc.html) | `/sign-in` after a failed or cancelled sign-in | Exists as a state of sign-in. | 03 §19; 02 §8 |
| Plan | [`plan.png`](screens/plan.png) | [`Main.dc.html`](screens/source/Main.dc.html) | `/plan` | Exists. | 03 §1–4 |
| Practice session | [`session.png`](screens/session.png) | [`Sessao.dc.html`](screens/source/Sessao.dc.html) | `/practice` | Exists. | 03 §5–15 |
| Exercise editor | [`exercise-editor.png`](screens/exercise-editor.png) | [`Exercicio.dc.html`](screens/source/Exercicio.dc.html) | `/exercises/new`, `/exercises/:id` | Exists. | 03 §11–15 |
| Exercise list | [`exercise-list.png`](screens/exercise-list.png) | [`Exercicios.dc.html`](screens/source/Exercicios.dc.html) | `/exercises` | Exists. | 03 §16 |
| Progress | [`progress.png`](screens/progress.png) | [`Progresso.dc.html`](screens/source/Progresso.dc.html) | `/progress` | Proposed route. | 03 §17–18 |
| Gallery | [`gallery.png`](screens/gallery.png) | [`Galeria.dc.html`](screens/source/Galeria.dc.html) | `/gallery` | Proposed route. | 03 §20 |
| Published plan | [`published-plan.png`](screens/published-plan.png) | [`Publicacao.dc.html`](screens/source/Publicacao.dc.html) | `/gallery/:id` | Proposed route. | 03 §21–22 |
| My plans | [`my-plans.png`](screens/my-plans.png) | [`Planos.dc.html`](screens/source/Planos.dc.html) | `/plans` | Proposed route. | 03 §23–24 |
| States (specification board) | [`states.png`](screens/states.png) | [`Estados.dc.html`](screens/source/Estados.dc.html) | none | Not a page: states of the tuner, recorder, loading and offline. | 03 §9–10; 04 §3.1–3.2 |
| Brand (specification board) | [`brand.png`](screens/brand.png) | [`Marca.dc.html`](screens/source/Marca.dc.html) | none | Not a page. | 05 |
| Themes (specification board) | [`themes.png`](screens/themes.png) | [`Temas.dc.html`](screens/source/Temas.dc.html) | none | Not a page: the same components in dark and light. | 01 §8 |

"Documented in" gives the file number and section: `03 §25` is `03-domain-components.md`, section 25.

## 3. What each source shows beyond the picture

A picture shows one state. The sources hold the others.

| Screen | States in the source that the picture does not show |
|---|---|
| Sign in | Four states chosen by the `estado` property: normal, restricted area, cancelled, failed. |
| Plan | Empty day; no block selected; library filter with no result. |
| Practice session | Timer running and finished; each tool panel (metronome, tuner, fretboard, recorder); session summary; block with no tools. |
| Exercise editor | Validation errors for video and audio links; every fretboard mode (scale, chord, scale plus chord, manual) and region (whole neck, fret range, CAGED, notes per string); left-handed mirror; saved confirmation. |
| Exercise list | Delete confirmation; filter with no result. |
| Published plan | Copied panel and its two outcomes; report panel, its error and its confirmation. |
| My plans | Empty state (`vazio` property); delete confirmation; publish errors. |
| Landing page | Demo paused. |

## 4. How the pictures were made

- Rendered from the sources in the design tool's viewer at a 1440-point width, then cropped to the content height.
- Fonts were installed locally from the same families (Inter, Space Grotesk, JetBrains Mono) in the Latin subset. The flat and sharp signs (♭, ♯) fall back to another font in the pictures; in a browser with the web fonts they come from the design's own families.
- Dates and "today" markers reflect the day of capture (a Tuesday). Sample names in brackets, such as `[Nome]`, are placeholders, not content.
- The pictures are of the dark theme only. No screen exists in the light theme or in English.

## 5. Defects found while capturing, and fixed

Capturing was the first time the screens were looked at rendered. Three defects were corrected in the sources before the pictures were taken:

1. Tablature bar lines did not line up between strings when a note carried a technique mark (session and editor).
2. The session tablature showed a light scrollbar on the dark surface.
3. The exercise editor still had the audio file upload area. It was removed; audio is added by link only, as decided.

Known and not fixed:

- In the plan week at 1440, long exercise names wrap to three lines inside a day column.
- In the tablature, a technique mark sits tight against the next note when notes are on adjacent positions.
