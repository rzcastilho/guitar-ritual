# Research — Practice Session Screen (016, breakdown `008-design-system/007-practice-screen`)

Phase 0 of [plan.md](./plan.md). After reading the code, the Technical Context had no
`NEEDS CLARIFICATION` left. The items below are the design decisions the rebuild needs. Each one
names the alternative it rejected. All of them were made headless, with no human to ask.

## Starting point (what exists today)

Read from the code on 2026-12-09:

- **Server: `lib/guitar_ritual_web/live/practice_live.ex`** (138 lines).
  - `mount/3` assigns `plan?`.
  - It answers the hook's `load` and `load_day` events, replying through `{:reply, map}` only.
  - It renders `<Layouts.frame>` with `page_header#practice-page-header` (`h1#practice-heading`), the server no-plan state `#practice-no-plan`, the polite `#practice-status`, the assertive `#practice-alert`, and the hook root `div#practice-engine[phx-hook=PracticeEngine][phx-update=ignore]`.
  - Server copy comes from `lib/guitar_ritual_web/practice_messages.ex`.
  - Domain logic lives in `GuitarRitual.Practice` (`open/3`, `open_day/3`, `record_fact/2`, …) and `GuitarRitual.Plans`.
- **Client: `assets/js/practice/engine.ts`** (1,670 lines) draws the whole session with `el()` (`createElement` + `textContent`).
  - `ensureFrame()` builds `#practice-header-slot`, then `.practice-layout` holding `#practice-main` (summary slot, focus slot, the persistent `section#practice-material`) **before** `#practice-blocks-slot`. The layout is a 2-column grid from 768 px.
  - `focusView()` puts the timer, controls, the metronome (`metronomeView()`), the tempo log (`tempoLogView()`), the tools list (`toolsView()`, a "Metrônomo — disponível em breve" list) and the zero notice `#practice-zero` all in one section.
  - `onClick` routes by button id.
  - `updateLive()` rewrites only `#practice-timer` and the focused item's `.practice-remaining` every 250 ms.
- **Pure modules.**
  - `session.ts`: `blockStatus` → `completed | in_progress | pending`; `completeBlock`/`nextPending` wrap to the next pending block.
  - `timer.ts`: `formatClock` → `m:ss`, rounding up.
  - `metronome.ts`: audio look-ahead scheduler plus the `onBeat` callback, delivered on `requestAnimationFrame` at `heardAt`.
  - `tempo_log.ts` (model, `LogGuard`), `material.ts` (clip picker and `createClipPlayerView("practice-player", …)` in the **default** layout), `outbox.ts`, `store.ts`, `chime.ts`, `audio.ts`.
- **Accessibility today.**
  - `output#practice-timer` already has `aria-live="off"`. Status messages go to `#practice-status`.
  - The zero message is also written to `#practice-alert` (`role=alert`, assertive).
  - Block buttons use `aria-pressed`.
  - The header has a native `<progress id="practice-progress">` with `aria-valuetext` and `#practice-progress-text` ("{done} de {total} min").
- **CSS: `assets/css/app.css`.**
  - Practice rules span ≈ 2046–2427, the clip player ≈ 2430–2638, the metronome ≈ 2639–2777 and the tempo log ≈ 2778–2827. All of these sit **outside** any `@tokens-only` block and use raw rem/px values.
  - `.gr-container:has(#practice-engine)` caps the page at 64 rem.
  - `.metronome-mark` has `transition: transform 0.08s, background-color 0.08s` and scales the current beat. This conflicts with FR-011.
- **Reusable pieces already in the product.**
  - Shared styles: `.card`, `.well`, `.notice` (public-pages block), `.chip`, `.primary-button`/`.secondary-button`, `.icon-button-circular`, `.pending-meta`, `.save-indicator`.
  - The design clip-player layout (`layout: "design"`, used by the 014 editor preview).
  - The 012 state modules (`LoadState`, `cardSkeleton`, `loadFailed`, `SaveIndicator`, connection/pending sources).
  - The theme control's rectangular segmented styling (`.theme-options`, `aria-pressed`).
  - The codebase has **no** tab set (`role=tablist`) and no progress-bar component.

Conclusion: this is a presentation rebuild of one client hook (`engine.ts`) plus small pure
additions (`session.ts`, `timer.ts`), one CSS section and catalog copy. The server protocol,
domain contexts, stored data, offline queue and audio scheduler do not change.

---

## R-01 — Keep the hook-drawn screen; split the renderer out of `engine.ts`

**Decision**: The `PracticeEngine` hook keeps drawing the session from local state (Principle II;
stack row "Practice engine"). The view-building functions move from `engine.ts` into a new
`assets/js/practice/render.ts`. These are pure functions `(view state, handlers-free) → HTMLElement`
for the header, block list, timer card, tools column, metronome panel, tempo log card and summary.
`engine.ts` stays the controller: state, timer, metronome, outbox, events, focus and live updates.
Click routing by id is kept.

**Rationale**: The engine file would pass 2,000 lines with the new tab set, transport and
notice. 015 used the same split (`plan/render.ts`), and Vitest can test markup without a socket or
an AudioContext.

**Alternatives rejected**: (a) Move rendering to the server (HEEx). That would add a server round
trip per event and break offline practice and Principle II. (b) Keep every renderer inside
`engine.ts`. That makes the file harder to review, and render tests would need the whole engine.

## R-02 — Three flex-wrap columns in source order list → main → tools

**Decision**: `ensureFrame()` builds `div.practice-layout` with three children in source order:

- `#practice-blocks-column`: `flex: 1 1 260px`.
- `#practice-main`: `flex: 999 1 440px`. It holds the summary/timer slot, the persistent `#practice-material` and a new `#practice-log-slot`.
- `#practice-tools-column`: `flex: 1 1 340px`.

All columns get `min-width: 0`. The layout itself is `display:flex; flex-wrap:wrap; gap: var(--gr-space-10)`.

The `.gr-container:has(#practice-engine)` 64 rem cap is removed, so the page uses `size.container` (1360).

Each column is a named region:
- `aria-labelledby` the list heading ("Blocos da sessão").
- The timer card heading.
- The tools heading ("Ferramentas do bloco").

The 320-pt margin rule reuses the shell's existing `(max-width: 480px)` exception, the only
breakpoint the token test allows. No new breakpoint is added.

**Rationale**: This is DS-04 § 1.2 exactly: base widths, the middle column grows, and the columns
stack on their own in reading order. The flex-wrap pattern is proven by 015's plan layout.

**Alternatives rejected**: (a) CSS grid with `@media` breakpoints. The spec forbids fixed
breakpoints, and grid cannot reorder when stacking without changing the order. (b) Putting the
tools inside `#practice-main` on narrow screens. That would duplicate DOM, and FR-001 fixes the
source order.

## R-03 — Block list item: number/check, name, one meta line with the state word

**Decision**: Each `li > button#practice-block-{id}.practice-block` keeps `aria-pressed` (true for
the block in focus, "as today") and `data-status`. Contents:

- `span.practice-block-number` (28 pt circle, the order number, `aria-hidden`). For a completed block it becomes a check icon on the `accent.default` background.
- `span.practice-block-name` (weight 500).
- `span.practice-block-meta`: `practice.block.meta` "{category} · {minutes} min · {state}", 13 `text.tertiary`. The state word comes from `practice.state.*`.
- `span.practice-remaining`: unchanged rule; "MM:SS restantes" for a partially practiced pending block.
- `span.practice-pending-mark`: unchanged.

Styling:
- `bg.surface`, `radius.lg`, padding 10 × 14, min-height 68.
- A 2-pt border is always present: `border.subtle`, or `accent.default` plus `bg.day-selected` in focus. Focus marking therefore never shifts layout.
- The category swatch and the separate state icon are removed. The state is the word, and completion is also the check.

**Rationale**: DS-03 § 5 and FR-002/003. The always-present border is the zero-shift technique 015 used.

**Alternatives rejected**: (a) `aria-current="step"` instead of `aria-pressed`. The spec says "as
today", and existing tests read `aria-pressed`. (b) Keeping the category dot. It is not in DS-03 § 5,
and the category is already a word in the meta line.

## R-04 — Progress bar: restyled native `<progress>` in the header

**Decision**: Keep `progress#practice-progress` (max = total minutes, value = done) with its
`aria-labelledby`/`aria-valuetext`, plus `#practice-progress-text` "{done} de {total} min". These sit
in the engine header above the columns, at the right as in `session.png`, with the label "Progresso"
(new key `practice.header.progress_label`). Styling follows DS-02 § 9: 8 pt tall pill, `bg.selected`
track, `accent.default` fill, via `::-webkit-progress-*` / `::-moz-progress-bar`.

**Rationale**: A native progress element exposes min, max and value (DS-04 § 4.3) without ARIA
reimplementation, and the ids are already used by tests.

**Alternatives rejected**: A `div[role=progressbar]`. It reimplements native semantics for no gain.

## R-05 — Time format "MM:SS" everywhere through `formatClock`

**Decision**: `formatClock(ms)` pads minutes to at least two digits: `${String(minutes).padStart(2,"0")}:${ss}`.
That gives "07:42", "15:00", "00:09" and "120:00". Seconds still round up, so "00:00" appears only at
true zero. The same function feeds the timer, the list's "restantes" text and the status
announcements, so the product has one format.

**Rationale**: FR-005 and the clarification. A single formatter avoids two clocks disagreeing.

**Alternatives rejected**: Padding only the big timer. Users would then see "9:00 restantes" next
to "09:00". This is a deliberate change listed in SC-003, and the Vitest/Playwright expectations
that read "10:00"/"0:00"/"4:57"/"9:00 restantes" are updated. `timerSeconds()` in
`e2e/support/practice.ts` already parses `m+:ss`.

## R-06 — Timer card structure and transport

**Decision**: `section#practice-focus.card.practice-timer-card` (padding `space.11`, centered,
gap `space.9`, `aria-labelledby=practice-focus-heading`) contains, in order:

1. `p#practice-overline`: "{category} · {minutes} min". This is the existing `practice-focus-meta` text, now with CSS `text-transform: uppercase` and `letter-spacing: var(--gr-font-letter-spacing-overline)`. It is the only uppercase element.
2. `h2#practice-focus-heading` (`title` 26, tabindex -1).
3. `p#practice-instructions` (`text.secondary`, max-width 520).
4. `div#practice-notes-well.well`: `h3` "Suas notas para este bloco" plus `p#practice-notes` with `white-space: pre-line`, left-aligned. Shown only when notes exist.
5. `output#practice-timer` (`font.size.timer` 96, display 700, line-height 1, `.gr-numeral` tabular, `aria-live="off"`).
6. `div.practice-transport`, spaced `space.8`:
   - `button#practice-prev.icon-button-circular` (48, `aria-label` "Bloco anterior").
   - The large primary `#practice-start` / `#practice-pause` with a play or pause icon.
   - `button#practice-next.icon-button-circular` (48, "Próximo bloco").
7. `#practice-zero` notice (R-07).
8. `div.practice-timer-actions`: `#practice-restart` (outline) and `#practice-complete` (secondary). For a completed block, `p.practice-completed` replaces the start, pause and complete buttons, as today.

At the ends of the list, prev and next get `aria-disabled="true"` rather than native `disabled`.
They stay focusable and keep announcing that they are unavailable, and the click is ignored. This
is the same pattern as `#practice-start` at zero today.

**Rationale**: DS-03 § 6, items 1–8, and FR-005. `aria-disabled` keeps keyboard focus from
vanishing when the user reaches the last block with "next".

**Alternatives rejected**: Native `disabled`. Focus would drop to `<body>` after pressing "next"
onto the last block.

## R-07 — End-of-time notice: inside the card, polite, announced once

**Decision**: `div#practice-zero.notice.notice-info[role=status]` sits inside the timer card below
the transport. It has an `accent.default` border and no icon. It contains:
- `strong.notice-title` "Tempo esgotado." (`practice.zero.title`).
- The text `practice.zero.message` "Conclua o bloco ou reinicie o cronômetro."
- `#practice-zero-complete` (secondary) and `#practice-zero-restart` (outline).

The engine stops writing the zero message to the assertive `#practice-alert`. To announce exactly
once, the engine keeps a `zeroAnnounced` flag per block-zero event:
- On the first render at zero, the notice is inserted with an empty body and filled on the next animation frame. A content change in a polite live region is what assistive technology announces.
- Later re-renders while the block is still at zero (for example a metronome tempo change rebuilds the card) insert the notice already filled. There is no content change, so there is no new announcement.
- The flag resets on restart, complete or block change.

The zero chime keeps playing.

**Rationale**: FR-006 and SC-005. DS-02 § 8 makes the informational notice polite, and DS-04 § 4.4
lists "block time is up" as polite.

**Alternatives rejected**: (a) Keep `#practice-alert`. It is assertive, and the spec says polite.
(b) Announce through `#practice-status` and give the notice no live role. The clarification fixes
`role=status` on the notice, and two regions would risk a double announcement.

## R-08 — Previous/next block

**Decision**: Add the pure function `session.ts` `adjacentBlock(state, focusId, direction)`. It
returns the neighbor in plan order or `null`, with no wrapping. The engine handles `#practice-prev`
and `#practice-next` by calling its existing `selectBlock(id)` path, which pauses the running timer,
keeps its remaining time, announces `practice.status.focus` and puts focus on
`#practice-focus-heading`. One exception to that focus rule: if the activated button still exists
and is still enabled, focus stays on it, so repeated presses work. The tools tab resets to the
first tab (R-10).

**Rationale**: This matches the clarification ("exactly as selecting another block in the list")
and reuses the tested selection path.

**Alternatives rejected**: Moving focus to the heading on every press. Keyboard users would need to
tab back to the transport after each step.

## R-09 — Completing a block: focus and next block

**Decision**: Unchanged logic. `completeBlock`/`nextPending` already pick the next pending block
after the completed one, wrapping, and move keyboard focus to `#practice-focus-heading`. With none
left they show the summary and focus `#practice-summary-heading`. The tests are kept and
re-pointed at the new markup.

**Rationale**: The 006 behavior already equals FR-007.

## R-10 — Tools column: a full-width tab set and a single-sentence empty state

**Decision**: A pure `toolTabs(block)` (in `render.ts`, or `session.ts` if logic grows) returns the
built tools of a block in the fixed order `metronome, tuner, recorder, fretboard_scales`. "Built"
is defined by a constant set, `BUILT_TOOLS = ["metronome"]`. The metronome counts only when
`hasMetronome(block)` is true, meaning the tool is present and both tempos are set.

The tools column is `section#practice-tools.card` (side-panel padding `space.9`) with
`h2#practice-tools-heading` "Ferramentas do bloco" and the note "Definidas no plano para este
bloco" (13 `text.tertiary`). Then:

- **With at least one tab**: `div#practice-tool-tabs[role=tablist][aria-labelledby=practice-tools-heading]` is a full-width rectangular segmented control.
  - Each tab is `button#practice-tool-tab-{tool}[role=tab][aria-selected][aria-controls=practice-tool-panel-{tool}]` with roving `tabindex` (0 on the selected tab, −1 on the others).
  - Under it, `div#practice-tool-panel-{tool}[role=tabpanel][aria-labelledby=practice-tool-tab-{tool}][tabindex=0]` holds the panel. Today that is the metronome.
  - The strip is shown even with one tab.
  - Keys: Left/Right wrap, and Home/End select and focus the first/last tab. With one tab every key keeps it selected.
  - The selected tool is engine state, reset to the first tab when a block takes focus.
- **With no tab**: `p#practice-tools-none` reads `practice.tools.none` "Este bloco não tem ferramentas — vincule-as {link}." `{link}` is filled with `a#practice-tools-plan-link[href=/plan]` "no plano" (`practice.tools.none_link`). The sentence is split at the placeholder and built from text nodes and the anchor, with no `innerHTML`.

`practice.tools.soon`, `practice.tools.plan_link` and the `#practice-tools-list` "coming soon" list
are removed.

**Rationale**: FR-013, FR-014 and FR-019. DS-02 § 2.3 says a segmented control that switches
content is exposed as a tab set, and the tool tabs are the one full-width use. The `BUILT_TOOLS`
constant means the tuner, recorder and fretboard waves only add a name and a panel.

**Alternatives rejected**: (a) `aria-pressed` buttons, as in the theme control. That is wrong
semantics for switching a panel (DS-02 § 2.3). (b) Hiding the strip with a single tab. That is
rejected by clarification. (c) Two catalog fragments ("…vincule-as" + "no plano") concatenated.
Word order varies by language (Principle V), so one sentence with a `{link}` placeholder is used
instead.

## R-11 — Metronome panel moves to the tools tab; markup restyled, behavior untouched

**Decision**: `metronomeView()` moves to `render.ts` and renders inside the metronome tab panel:
- `section#metronome` (centered, gap `space.9`) with a visually hidden `h3#metronome-heading` "Metrônomo". The tab already names the panel visually, and the heading keeps the region name and the existing test anchor.
- `ol#metronome-indicator[aria-hidden]`: one `li.metronome-mark` per beat, 18 pt, `border.strong`, gap `space.6`. `[data-current]` is filled with `accent.default`. The accent-size variant and the `transform: scale` are removed, and `transition: none` is set unconditionally (R-12).
- `p.metronome-tempo` holding `output#metronome-bpm` (72, display 700, tabular) and `span.metronome-unit` "bpm" in `text.tertiary`.
- `div.metronome-steps[role=group]`: a 4-column grid (gap `space.4`) of `#metronome-step-{m5,m1,p1,p5}` (44, `radius.md`, `bg.raised`, `border.control`). Their labels are unchanged.
- `div.metronome-actions`: a 2/3 + 1/3 grid holding `#metronome-toggle` (primary, height 48) "Ligar metrônomo"/"Parar metrônomo" and `#metronome-tap` (outline) "Tap".
- `fieldset#metronome-signature`: the legend in 13 ("Compasso"). The pill segmented control styles the existing radio inputs: `bg.raised` track, `radius.pill`, items at least 44 high, selected `bg.selected-on-raised`.
- The existing `#metronome-mute-video` switch, `#metronome-beat-text` and `#metronome-sound-message` follow, in their current order.

`#metronome-origin` and `#metronome-target` move to the tempo log header (R-13).

The toggle's visible text carries its state, so `aria-pressed` and the separate `#metronome-state`
text are dropped. A button whose label changes must not also report a pressed state, because it
would read as "Parar metrônomo, pressionado". `practice.metronome.turn_on`/`turn_off` are revalued
to "Ligar metrônomo"/"Parar metrônomo" (en "Start metronome"/"Stop metronome"), and
`sound_blocked` is revalued to point at "Ligar metrônomo".

Scheduler, tap (`pointerdown`), tempo bounds, signature change at bar start, mute while video
plays, offline audio and the `data-metronome*` root attributes are untouched.

**Rationale**: DS-03 § 8, FR-010 and FR-011. The panel is a move plus a restyle, and
`metronome.ts` has no DOM.

**Alternatives rejected**: (a) Keep `aria-pressed` with a changing label. That is a WAI-ARIA
anti-pattern. (b) Keep "Turn on"/"Turn off" with `aria-pressed`. The spec fixes the "Start/Stop
metronome" text.

## R-12 — Beat indicator coincides with the click

**Decision**: Keep the current paint path. `Metronome.onBeat` fires from `requestAnimationFrame`
at the beat's `heardAt` time (output-latency corrected), and the engine toggles `data-current` on
the marks in that same frame. The change is CSS only: `.metronome-mark` gets `transition: none`
always and loses `transform`. The existing `__metronomeProbe` (`paints`, `late`) and
`practice-metronome-timing.spec.ts` stay the automated proof. The plan adds one assertion: the
computed `transition-duration` of `.metronome-mark` is `0s`, and the paint lateness stays within
one frame (≤ 17 ms at 60 Hz).

**Rationale**: FR-011 and SC-004. The 80 ms transition was the only thing delaying the visual.
Audio timing is not touched, so the 5 ms spacing limit keeps its existing verification.

**Alternatives rejected**: Driving the indicator from `setTimeout`. That is less accurate than rAF
aligned to the audio clock and is forbidden for click timing in spirit (stack row "Metronome").

## R-13 — Tempo log card below the material

**Decision**: `tempoLogView()` moves to `render.ts` and renders into `#practice-log-slot`, after
`#practice-material` in `#practice-main`, only when `hasMetronome(block)`. Structure:

- `section#tempo-log.card` with `h3#tempo-log-heading` "Andamentos limpos · {count}". The DS-03 § 7 level is kept, and the existing heading text and count stay.
- `p#tempo-log-hint` (13 `text.tertiary`) holding `span#metronome-origin` · `span#metronome-target` (existing keys and ids).
- `button#tempo-log-add.secondary-button`: `practice.tempo_log.add`, revalued to "Registrar {bpm} bpm limpo" / "Log {bpm} bpm clean".
- The existing `#tempo-log-save-indicator`.
- Either `ol#tempo-log-list.tempo-log-tokens` (wrapping flex) of `li#tempo-entry-{id}.tempo-token`, or `p#tempo-log-empty` (`text.secondary`, revalued `practice.tempo_log.empty`).
  - Each token uses `bg.page`, `border.subtle`, `radius.md` and padding 8 × 14.
  - Each token shows `span.tempo-token-date` (13 `text.tertiary`, the localized short date), `span.tempo-token-value` "{bpm} bpm" (display 600) and the pending text `span.pending-meta`.
  - Each token keeps `button#tempo-entry-delete-{id}` (44 × 44 target, `aria-label` unchanged).
  - Pending tokens keep `data-pending="true"`, which gives the dashed border from 012.

Entries are oldest to newest. The focus-after-delete rule is unchanged. `refreshMetronome()` keeps
rewriting the add button's text on tempo change, so the value always equals the metronome's tempo.

**Rationale**: FR-009 and DS-03 § 7. The ids stay, so the 008 tempo specs keep their selectors.

**Alternatives rejected**: Combining origin and target into the design's single `session.tempoHint`
sentence. That would lose the existing "from your last clean tempo ({date})" detail and the ids
used by `practice-tempo-origin.spec.ts`.

## R-14 — Clip player switches to the design layout

**Decision**: `material.ts` creates the player with `createClipPlayerView("practice-player", …,
{layout: "design"})`, the same component the 014 editor preview uses:
- Media button over the 16:9 `bg.media` area, with the clip name in the corner.
- `.clip-player-bar` with elapsed / thin progress / length.
- Controls: restart (secondary), loop (chip), speed pills, and "Abrir no YouTube".

`#practice-material` becomes a card (`.card`, `h2#practice-material-heading`). The clip picker
buttons follow DS-03 § 14 (min-height 48, padding 6 × 14, name 14/500, range 12 `text.tertiary`,
single-selection rule with `aria-current` kept).

Layout differences tests must absorb:
- `#practice-player-position` does not exist in the design layout. Assertions move to `#practice-player-elapsed`.
- `#practice-player-play` is now the media button. Its id and label are unchanged.

Behavior (start/end, loop, speed, failure box, retry, open on YouTube, pause on leaving) is unchanged.

**Rationale**: FR-012. Reusing the component's existing design layout avoids a second player markup.

**Alternatives rejected**: Restyling the default layout with CSS only. That cannot place the media
button over the video and leaves two diverging player looks.

## R-15 — Summary as the emphasis card

**Decision**: `section#practice-summary` gets `.card.card-emphasis`. `.card-emphasis` is a new
shared modifier, `border-color: var(--gr-color-accent-default)`, in the `shared-components` block.
It renders in the timer slot of `#practice-main`, with existing content and ids. While the summary
shows, the tools column and the material and log slots are empty and hidden. The list stays, and
selecting a block shows the timer card again (existing behavior).

**Rationale**: FR-015 and DS-02 § 5, where the emphasis card's single use is this summary.

## R-16 — Copy and catalogs

**Decision**:
- New strings go to `assets/js/i18n/locales/{pt-BR,en}.json` under existing `practice.*` ids where they exist, revalued to design copy. Only missing strings get new ids. The full list is in [contracts/catalog-keys.md](./contracts/catalog-keys.md).
- The server Gettext catalog changes only if the heading region names need server copy. They do not: all region headings are client-rendered.
- `catalog_coverage_test.exs` contract lists are updated for added and removed keys.
- No string is uppercase in the catalog. Uppercase comes only from CSS on the overline.

**Rationale**: Principle V and FR-017.

## R-17 — Styles: a new `@tokens-only practice-screen` block

**Decision**:
- The legacy practice, metronome and tempo-log CSS (≈ 2046–2427, 2639–2827) is replaced by one `/* @tokens-only begin practice-screen */ … end */` block using `--gr-*` tokens only. It is organized like 015: shared pieces first, then "US1 — …" sub-headers.
- Raw lengths that are not tokens (260/440/340 column bases, 68 min-height, 28 number, 18 marks, 48 transport, 520 instruction width) sit right after it in a "Practice screen layout lengths (016): not design tokens" section, as 015 did.
- The clip player's practice-only rules (≈ 2430–2638 `.clip-material`, `.clip-picker`) are folded into the block. The design-layout player rules from 014 are reused.
- `stylesheet_tokens_test.exs` gains a `practice-screen` describe: required selectors present, no color literals or legacy vars, no `@apply`, and `.metronome-mark` has `transition: none`.
- Reduced motion: the block uses no transitions except hover/focus color changes, which are zeroed under `prefers-reduced-motion` by the existing `interaction-states` rule.

**Rationale**: This matches the 015 precedent and the token enforcement already in the test suite.

## R-18 — Tests

**Decision**:
- **Vitest**:
  - New `practice_render.test.ts`: block item meta and check, timer card order, overline the only uppercase class, transport ends `aria-disabled`, tab set roles and keys, no-tools sentence with the inline link, tempo tokens, emphasis summary.
  - `practice_session.test.ts`: `adjacentBlock`.
  - `practice_timer.test.ts`: `formatClock` "07:42", "120:00", "00:00".
  - `practice_engine.test.ts`, updated:
    - prev/next pause and select.
    - Zero notice filled once.
    - Tab reset on focus.
    - The `#practice-main #practice-material` and `#practice-log-slot` order.
    - Revised copy.
  - `practice_material.test.ts`: design layout ids.
- **Playwright**:
  - New `practice-screen.spec.ts`, covering US1–US6 and SC-001/002/005/006/007:
    - Columns side by side at 1440.
    - Stacking order and no horizontal scroll at 320, 768, 1024 and 1920.
    - Uppercase uniqueness via computed `text-transform`.
    - Tab keyboard.
    - Polite notice.
    - 44-pt targets.
    - axe AA in both themes.
  - Updated: `practice-{a11y,timer,tools,today,leave,clips,clips-failures,clips-a11y,metronome,metronome-a11y,metronome-timing,metronome-mute,tempo-log}.spec.ts`, and `e2e/support/practice.ts`.
- **ExUnit**: `practice_live_test.exs` is unchanged apart from the removed alert dependency. It keeps `#practice-alert`, which other practice errors still use. Also updated: `catalog_coverage_test.exs` (keys) and `stylesheet_tokens_test.exs`.

**Rationale**: The constitution's quality gates. Every acceptance scenario maps to an automated
check ([quickstart.md](./quickstart.md) § 4).
