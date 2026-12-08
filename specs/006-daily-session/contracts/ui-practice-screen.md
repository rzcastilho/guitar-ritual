# Contract: Practice screen UI (`/practice`)

DOM ids below are stable test hooks (AGENTS.md: tests reference ids). Server-rendered parts are
HEEx in `PracticeLive`; everything inside `#practice-engine` is drawn by the `PracticeEngine` hook
with `textContent` (never `innerHTML` with user text). All visible strings come from Gettext
(`practice.*`) or `pt-BR.json` (`practice.*`); the pt-BR examples below are illustrative.

## 1. Server-rendered shell

| Id | Content |
|---|---|
| `#practice-heading` | `<h1>` "Praticar" (visually hidden once the engine renders the day header, still the page's h1) |
| `#practice-no-plan` | shown when the user has no plan: text + `<.link navigate={~p"/plan"} id="practice-no-plan-link">` (FR-001) |
| `#practice-engine` | `phx-hook="PracticeEngine" phx-update="ignore"`, `data-sound`, `data-view` (`loading`\|`rest`\|`session`\|`summary`) observable by tests |
| `#practice-status` | `role="status" aria-live="polite"`, `phx-update="ignore"` — start/pause/restart, block completed, pending/saved, focus moved |
| `#practice-alert` | `role="alert"`, `phx-update="ignore"` — zero message, failures |
| `#practice-loading` | inside the engine until `load` replies; "Carregando a sessão…" |

## 2. Header (`#practice-header`)

- `#practice-day` — day name + date ("Terça-feira, 8 de dezembro"), via `Intl.DateTimeFormat`
  with the document locale.
- `#practice-block-count` — plural ("3 blocos").
- `#practice-total` — "60 min".
- `#practice-progress` — `<progress max=total value=completed aria-labelledby aria-valuetext="30 de 60 min">`
  plus `#practice-progress-text` "30 de 60 min" (FR-002). Restart lowers it.
- `#practice-sync` — hidden when nothing is pending; else icon + "Pendente de envio (2)" (FR-017).

## 3. Block list (`#practice-blocks`, `<ol>`)

Each item `#practice-block-<id>` is a `<button type="button" aria-pressed="true|false">` (focus
block pressed) containing: exercise name, category (color swatch + name), duration ("10 min"),
state text `.practice-state` — "Pendente" / "Em andamento" / "Concluído" with icon — and, when
`remaining < duration` and not completed, "4:00 restantes"; a "pendente de envio" marker when one
of its facts is unsent. Scrolls inside its column; 30 items remain usable (FR-021). Selecting pauses
a running timer (FR-005).

## 4. Focus area (`#practice-focus`)

- `#practice-focus-heading` (`<h2>`, receives focus after a block change), category, duration.
- `#practice-instructions` — exercise instructions, `white-space: pre-wrap`, omitted if empty.
- `#practice-notes` — block notes with label "Notas do bloco", omitted when empty (US1-9).
- Timer: `#practice-timer` `<output>` "m:ss" (`aria-live="off"`; announcements go to
  `#practice-status`), `#practice-start` / `#practice-pause` (one visible at a time;
  `#practice-start` absent for a completed block and `aria-disabled` at 0:00), `#practice-restart`
  ("Reiniciar timer"), `#practice-complete` ("Concluir bloco"; hidden for a completed block, which
  shows "Concluído").
- Zero message `#practice-zero` (inside the focus area, also copied to `#practice-alert`):
  "Tempo esgotado. Concluir o bloco ou reiniciar o timer?" with `#practice-zero-complete` and
  `#practice-zero-restart`. Shown again without sound when a block at 0:00 is re-selected.
- Tools panel `#practice-tools`: lists tools on for the block by name ("Metrônomo") with
  "disponível em breve"; when none, "Nenhuma ferramenta ligada neste bloco" + `#practice-tools-plan-link`
  to `/plan` (FR-016). No material section (out of scope).

## 5. Summary (`#practice-summary`, replaces the focus area)

`<h2 id="practice-summary-heading">` "Sessão concluída" (focused when shown), "3 blocos · 30 min"
(plural), `#practice-summary-plan-link` to `/plan`. The block list stays visible; selecting a block
and pressing `#practice-restart` returns to the session view (FR-015). No Progress link and no tempo
line (out of scope).

## 6. Rest day (`#practice-rest`)

"Hoje é dia de descanso." + `#practice-rest-days`: seven buttons `#practice-rest-day-<1..7>` with
day name and block count; days with 0 blocks are `aria-disabled="true"` with "sem blocos". All
empty → note + `#practice-rest-plan-link` (US3-2). After a choice, the header shows the practiced
day's name ("Blocos de quarta-feira") and `#practice-choose-day` ("Escolher outro dia") returns to
the picker (FR-024). Offline: `#practice-rest-offline` explains that choosing needs the connection.

## 7. Accessibility rules (Principle V, FR-020)

- Every control is a native `<button>`/`<a>` with an accessible name; visible focus ring
  (`:focus-visible`), touch targets ≥ 44 × 44 px.
- No state by color only: state text + icon; category name next to its color.
- Announcements (`#practice-status`): "Timer iniciado, 10:00", "Timer pausado, 4:12 restantes",
  "Bloco concluído. Próximo: <nome>", "Pendente de envio", "Tudo salvo". `#practice-alert`: zero
  message, "Sem conexão…" failures. Never announced every second.
- Layout: one column < 768 px (list collapses above the focus area, focus area first in reading
  order after the header), two columns ≥ 768 px, max width at 1920 px; no horizontal scroll at 320 px.
- `prefers-reduced-motion: reduce` disables progress and view transitions.
- Contrast ≥ 4.5:1 checked by axe in every view (loading, session, at zero, summary, rest, offline
  pending).

## 8. Messages (what happened + what to do, no codes, FR-018)

| Situation | Text (pt-BR, illustrative) |
|---|---|
| Fact not sent (offline) | "Sem conexão. Seu progresso está guardado neste aparelho e será enviado quando a conexão voltar." |
| Session expired | "Sua sessão expirou. Entre novamente para enviar o progresso guardado." + link |
| Fact refused (422) | "Um registro da prática não pôde ser salvo. Continue praticando normalmente." |
| Load failed (retrying) | "Não foi possível carregar a sessão. Tentando de novo…" |
| Device clock invalid | "A data deste aparelho parece incorreta. Ajuste o relógio e recarregue a página." |
| Storage unavailable | "Este navegador não permite guardar o progresso no aparelho; mantenha a conexão até terminar." |
| Leaving with pending facts | browser's native `beforeunload` prompt |
