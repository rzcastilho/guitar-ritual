# UI Contract: Design System Conformance Fixes (Local Audit)

This contract lists, for each finding, the DOM hooks it relies on and the checks that measure it.
The DOM hooks are ids, classes and ARIA attributes.

- **Width notation.** Widths are CSS px viewport widths.
- **Default conditions.** Unless a row says otherwise, every check runs in the dark and light
  themes and in pt-BR and en-US.
- **Where the checks live.**
  - "PW" means Playwright: `e2e/tests/audit-045-layout.spec.ts` unless another spec is named.
  - "EX" means ExUnit.
  - "VT" means Vitest.
- **Tolerance.** Positions are compared within 1 px unless stated otherwise.

## 1. Screens, pictures and design sections (constitution, Development Workflow)

| Screen (route) | Picture | Builds from |
|---|---|---|
| Practice (`/practice`) | `screens/session.png`, `screens/states.png` | 02 §1, §5, §7, §8; 03 §4, §6, §7, §8, §9, §10, §27, §29; 04 §1.3, §3.1, §3.2 |
| Progress (`/progress`) | `screens/progress.png` | 02 §5, §9, §10; 03 §17, §18; 04 §3.1, §5.2 |
| Plan (`/plan`, `/plan/:id`) | `screens/plan.png` | 02 §1.4, §7, §8; 01 §6; 03 §1–4; 04 §1.2 |
| My plans (`/plans`) | `screens/my-plans.png` | 02 §1.4, §3, §6.4, §7; 03 §23; 04 §5.2 |
| Exercise list (`/exercises`) | `screens/exercise-list.png` | 02 §2.3; 03 §16; 04 §3.1 |
| Exercise editor (`/exercises/new`, `/exercises/:id`) | `screens/exercise-editor.png` | 02 §3, §8; 03 §11.2, §12, §13, §28.5; 04 §1.1 |
| Gallery (`/gallery`) | `screens/gallery.png` | 02 §2.3; 06 §8 |
| Published plan (`/gallery/plans/:key`, `/gallery/publications/:id`) | `screens/published-plan.png` | 03 §2, §21, §22; 04 §4.3, §6.3 |
| Publish plan (`/plan/:id/publish`, `/plan/:id/publish/update`) | No picture: the composition is recorded in 06 §8 | 02 §3, §5; 04 §4.3 |
| Account (`/account/export`, `/account/delete`) | No picture: 06 §8 | 02 §1.1, §3 |
| Landing (`/`) | `screens/landing.png` | 03 §25 |
| Sign in (`/sign-in`) | `screens/sign-in.png` | 03 §19; 04 §5.1 |
| Frame (all signed-in, public and system pages) | `screens/plan.png` (top bar), `screens/brand.png` | 02 §6.1, §6.2; 05 |
| Dialogs (every route with one) | No picture: new 02 §12 | 02 §12 (new) |

## 2. P1 and High findings (User Story 1)

| Id | Route, width | DOM hooks | Measured contract | Check |
|---|---|---|---|---|
| H1 | `/gallery/plans/:key`, `/gallery/publications/:id`; 320, 768, 1440 | `.gallery-exercise-row-name`, the row's description sibling | For every row, `name.bottom ≤ description.top`. The hit area is still ≥ 44 px high, measured through `elementFromPoint` 20 px above the text center. | PW |
| H2 | `/plan/:id/publish`, `/plan/:id/publish/update`; both languages | `<title>` | The title is translated: "Atualizar publicação · Fretmonk" / "Update publication · Fretmonk". Every `page_title.*` literal in `lib/` has a translation in both `.po` files. | EX `page_titles_test.exs`; PW audit title check |
| M1 | `/practice`; 320, 340, 360 | `#practice-timer` | `getClientRects().length === 1` and the height is one line (≤ 1.2 × font size). Font size is 72 below 360 and 96 from 360. | PW |
| M2 | `/practice`; 320 | `#practice-prev`, Start, `#practice-next` | All three tops are equal, and each is ≥ 44 × 44. | PW |
| S1/D5 | `/exercises/:id` (unsaved changes, clear tablature), `/gallery/publications/:id` (copy question), `/plan/:id` (leave); 320, 768, 1440 | `dialog.confirm-dialog[open]`, `.confirm-dialog-title`, `.confirm-dialog-text` | Dialog center vs viewport center ≤ 2 px on both axes. `::backdrop` computes to `--fm-color-bg-scrim`. Text top − title bottom = 8. | PW |
| M23 | Every signed-in route; 320 | `#main-nav .main-nav-list`, `[aria-current="page"]` | Every link's rect is inside `[0, 320]`. `scrollWidth === clientWidth` on the list. | PW |
| M14 | `/progress`; 320, both languages | `.progress-day-label`, `.progress-day-bar` | Each label has one client rect. All bar bottoms are equal (±1). The baseline element is present. | PW |
| L4 | `/plan/:id`, `/plan/:id/publish`, `/gallery/publications/:id`; 320, 768 | Block category text | "Aquecimento" has one client rect. | PW |
| P1 | `/plans`; 320 | Row with a 60-character unbroken name | `document.documentElement.scrollWidth ≤ 320`. | PW |

## 3. Primary actions and states (User Story 2)

| Id | Route | DOM hooks | Contract | Check |
|---|---|---|---|---|
| M4 | `/practice`, tuner and recorder blocks, no permission | `#tuner-allow`, `#recorder-allow` | Both are `.secondary-button` (not accent). Their tops are within 1 px when the wells share a row. The accent count in view is ≤ `ACCENT_EXCEPTIONS["/practice"]`. | VT `practice_render`; PW; audit |
| M18 | `/plan/:id` published | `#plan-publish`, `#plan-update-publication`, `#plan-withdraw` | On hover, the background is never the accent: it is `bg.selected` for secondary buttons and `bg.raised` for outline buttons. | PW hover |
| M16 | `/progress` with `failNextLoad("progress")` | `#progress-load-failed.load-failed`, `.load-failed-title`, `.load-failed-text`, retry button | The title has font weight 600. The text is `text.secondary`. The retry is `.secondary-button` with text "Tentar de novo" / "Try again". There are no `.progress-stat` and no `#progress-practice-today`. | EX `progress_live_test`; PW |
| M8 | `/exercises` with `failNextLoad("exercises")` | `#exercises-load-failed` | `#exercises`, `#exercises-empty` and `.exercise-group-empty` are absent from the DOM. | EX `exercises_live_test`; PW |
| M20 | `/plans`, rename open | `#plans-rename-form-{id}`, `#plans-rename-form-{id}-name` | The input has a control-color border ≥ 1 px. Input top − label bottom = 8. The Save button is `.secondary-button`. At most one accent fill is in view. The form occupies the name cell (the row's action column x is unchanged ±1). | EX; PW |
| M21 | `/plans`; 1440 | `.delete-button`, `.plans-delete-hint` | After the first press, the button's `getBoundingClientRect()` x and y change by ≤ 1. A second `mouse.click` at the same point deletes. | PW |
| L16 | `/practice`, microphone refused (fake microphone denied) | `#tuner-error .notice-icon`, recorder error `.notice-icon` | An icon element is present with `aria-hidden="true"`. | VT; PW |
| L17 | `/practice` offline; 320, 1440 | `#offline-banner .offline-banner-box` | The box's left and right edges equal the container content edges (±1) at 320 and 1440. The text contains all six tools in the active language. | PW `offline.spec.ts` (updated); VT `connection.test.ts` |

## 4. Composed screens (User Story 3)

| Id | Route | DOM hooks | Contract | Check |
|---|---|---|---|---|
| M3 | `/practice` with a block of 3 tools | `.practice-tool-well`, `.practice-tools-head` | Each well: `bg.page`, `border.subtle` 1 px, radius 12, padding 20. Wells are 16 apart. The note's y-center equals the title's (±2), and the note is at the right. | PW; audit well check |
| M5 | `/practice` | `.metronome-step`, `.tuner-string` | Radius 10, background `bg.raised`. | PW; audit radius check |
| M6 | `/practice` with a clip; 1440, 1920 | `.clip-player` (player root), material card | Player width = card content width (±1). | PW |
| M7 | `/practice` with no plan | `#practice-no-plan.card`, `#practice-no-plan-link` | The sentence is `text.secondary`. The link has class `primary-button`. Card radius 14. | EX; PW |
| L15 | `/practice` | `.page-header-main`, `#practice-instructions`, `#tempo-log-heading`, `#tempo-log-add` | Subtitle top − h1 bottom = 6 (±1). Instructions are `text.secondary`. The log button's y-center equals the heading's (±2), and the button is to its right. The heading text starts with "Registro de andamento" / "Tempo log". | PW; VT |
| M13 | `/progress` (sample and real data) | `.progress-stat`, `#progress-week`, `.progress-stat-value` | Cards: `bg.surface`, radius 14, padding 24 (stat cards 20). Value: 36 / 600. Header-to-card gap 24. | PW; audit |
| M15 | `/progress` | `.progress-day-bar`, `.progress-chart-baseline`, `.progress-row-latest`, `.progress-row-target`, `.progress-row-bar`, `.progress-row-note` | Bar width 24, top radii 4. The baseline has a `border.default` color. Latest 18 / 600. Target 13 `text.tertiary`. Meter 8 high. Note 13 `text.tertiary`. | PW |
| M9 | `/exercises/new`; 1024, 1440 | `#exercise-chords .section-head`, `#chord-labels-slot #chord-labels`, `.chord-draw`, `.chord-list` | The label mode is inside the head, at its right. Its visible label is "Mostrar dentro das notas" / "Show inside the notes". The draw well and the list share one row (tops ±1). The well is ≥ 400 wide at 1440. | PW `chords-layout.spec.ts` (updated); VT `chords_editor` |
| M10 | `/exercises/new`, new chord | `#exercise-chords` | Exactly one element has the orientation text and exactly one has the finger hint. `.chord-status` has a border and the text "Nenhuma nota marcada ainda." / "No note marked yet.". | VT; PW |
| M11 | `/exercises/:id` | `#exercise-chords`, `#exercise-fretboard` | `fretboard.top − chords.bottom = 28` (±1). | PW |
| M12 | `/exercises/:id` and `/practice` with a scale and no chord | `.fretboard[data-chord-highlight="false"] .fb-cell[data-kind="scale"] .fb-note` | Transparent fill, strong border, `text.primary`. With a chord highlighted, the layer style returns. | VT `fretboard_view`; PW `fretboard-layout.spec.ts` |
| M22 | `/gallery` | `#gallery-source.segmented.segmented-rect` | Same computed track and item styles as `/exercises` `#exercise-origin`: track `bg.page`, item radius 8, no item border. | PW |
| L21 | `/plan/:id/publish`, `/update` | `#publish-form` closest `.card` | The form is inside a `.card`. | EX |

## 5. Low findings and suggestions (User Story 4)

| Id | Contract | Check |
|---|---|---|
| L1 | At 1440 the top bar height is equal (±1) on `/`, `/sign-in`, `/plan`, `/terms`, `/privacy`, `/offline` and 404. | PW |
| L2 | At 320 the brand symbol's left edge = the container content left (16) on `/sign-in`, `/plan`, `/terms`, `/` and `/offline`. | PW |
| L3 | At 768 on `/plan`, the account trigger's y-center equals the brand's (±2). No top-bar child sits alone on a row. | PW |
| L5 | At 1440 on published `/plan/:id`, the aside items' y-centers are equal (±1). | PW |
| L7 | `.library-item-icon` color equals its row's text color. | PW |
| L8 | At 768 and 320, `#plan-library.top < #plan-main.top`, and the library comes first in DOM order. | EX DOM order; PW |
| L9 | On `/plans`, title top − back link text bottom ≤ 8 (as on `/exercises/:id`). The audit's back-link check passes. | PW; audit |
| L10 | A team-copied plan shows "Copiado da equipe Fretmonk" / "Copied from the Fretmonk team" on `/plans` and in the `/plan/:id` header. | EX `plans_live_test`, `plan_live_test` |
| L11 | The `#exercise-category` legend bottom + 8 = the chips' top. The base-fret label sits above the stepper with an 8 gap. | PW |
| L12 | The clip, audio and chord "added" lines have class `inline-confirmation`, color `text.success`, size 14, weight 400. | PW; VT |
| L13 | `#tablature-status` is 14. `.degree-quick` radius is 999. | PW |
| L14 | `/exercises` row status: weight 400, `text.tertiary`. At 320 the dot's y-center equals the name's first line. The origin control is one row. | PW |
| L18 | Report without a reason: the reason text appears once (`#report-reason-error`), and the reason group's `aria-describedby` contains it. | EX `gallery_report_live_test` |
| L19 | axe `landmark-unique` passes on `/gallery/plans/:key` and `/gallery/publications/:id`. | PW `gallery-a11y` |
| L20 | On `/account/export` and `/account/delete`: icon-to-text gap = 6. The delete-field hint is 8 below the field. The label is 8 above it. | PW |
| L22 | `.landing-card` and `.landing-demo-frame` radius 20. `.landing-closing-panel` radius 28. The two lower feature cards have equal heights (±1). | PW `landing-layout.spec.ts` |
| L23 | The landing badge names both languages. The landing and sign-in texts name metronome, tuner and recorder, plus tablature and fretboard. | EX `landing_test`, `catalog_test` |
| L24 | pt-BR `/progress` contains none of "Tempo por exercício", "tempo limpo", " meta". The chart sentence uses a lower-case weekday. The sample row reads "Arpejos com sweep". | EX `progress_live_test` |
| L6 | `#practice-today`, practice Start, the recorder and player play buttons, and `#progress-practice-today` use `hero-play-solid`. | EX; VT |
| S2 | `#gallery-copy-yes` reads "Tornar ativo" / "Make active". | EX |
| S3 | `#practice-summary-progress-link` is a `.secondary-button` "Ver progresso" / "See progress". | VT |
| S5 | The landing metronome card shows the tempo value once. | EX `landing_test` |

## 6. Accessibility and stylesheet invariants (FR-018, SC-008)

- 44 px targets stay intact everywhere: `targets.ts` and the audit check them.
- Focus rings and contrast are unchanged in both themes. The scrim sits behind the dialog, not
  behind text.
- Reduced motion: no new transition is added. The existing `prefers-reduced-motion` rules cover
  the hover changes.
- axe A/AA on the changed views reports 0 violations:
  - `a11y.spec.ts` and `gallery-a11y.spec.ts`
  - plus `/progress`, `/plans` (rename open) and `/practice` (tools on), added to
    `audit-045-layout.spec.ts`
- `stylesheet_tokens_test.exs` stays green:
  - no raw value in any `@tokens-only` block
  - the new rules sit inside the existing blocks of their screen
- No new hard-coded string. `catalog_coverage_test.exs` stays green.
