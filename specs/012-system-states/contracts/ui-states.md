# UI Contract: System States

DOM ids, structure, appearance and accessibility of every state. Tests (ExUnit `has_element?`,
Vitest, Playwright) select by these ids and attributes. Tokens are `tokens.css` custom properties
(`--gr-color-*`, `--gr-radius-*`); no new token.

## 1. Skeleton

**Regions**

| Screen | Region id | Shape | `aria-label` (catalog) | Rendered by |
|---|---|---|---|---|
| Exercise list | `#exercises-region` (wraps `#exercises`) | 6 list rows | `state.loading.exercises` | `ExerciseList` hook (client) |
| Plan | `#plan-board` | 7 list rows | `state.loading.plan` | `PlanBoard` hook via `LoadState` |
| Practice session | `#practice-engine` | 1 card | `state.loading.session` | `PracticeEngine` hook via `LoadState` |

**Structure**

```text
<region aria-busy="true" aria-label="…">        ← only while loading
  <div class="skeleton" data-skeleton aria-hidden="true">
    list:  <div class="skeleton-row">            ← same padding/border/radius as the real row
             <span class="skeleton-dot"></span>  ← 12×12, radius circle, bg.selected
             <span class="skeleton-bar" style="--w: 62%"></span>   ← 14 high, radius.xs, bg.selected
             <span class="skeleton-bar skeleton-bar-sm" style="--w: 38%"></span> ← 10 high, bg.raised
           </div> × N (widths vary per row from a fixed list)
    card:  <div class="skeleton-card">           ← card padding/border/radius
             <span class="skeleton-bar skeleton-heading"></span>  ← 18 high
             <span class="skeleton-bar"></span>                   ← text bar
             <span class="skeleton-field"></span> × 3             ← 44 high, radius.md
           </div>
  </div>
</region>
```

Rules: shown only after 300 ms of loading (never for loads that finish sooner); no animation of
any kind (no shimmer); removed in the same frame the content or the failure block is inserted.
Content present in the first paint never shows a skeleton.

## 2. Load failure

```text
<div id="<screen>-load-failed" class="load-failed">        ← in place of the content
  <p class="load-failed-title" tabindex="-1">…title…</p>    ← weight 600, text.primary
  <p class="load-failed-text">…what to do…</p>              ← text.secondary
  <button type="button" id="<screen>-load-retry" class="secondary-button">Try again</button>
</div>
```

| Screen | ids | Title key | Text key | "Try again" does |
|---|---|---|---|---|
| Exercise list | `#exercises-load-failed`, `#exercises-load-retry` | `state.load_failed.exercises.title` | `state.load_failed.text` | `phx-click="retry_load"` (server) or hook `pushEvent("retry_load")` after a client timeout |
| Plan | `#plan-load-failed`, `#plan-load-retry` | `state.load_failed.plan.title` | `state.load_failed.text` | `Board.load()` |
| Session | `#practice-load-failed`, `#practice-load-retry` | `state.load_failed.session.title` | `state.load_failed.text` | `Engine.load()` now (cancels the pending back-off) |

The exercise-list failure renders inside `Layouts.frame` (top bar and navigation stay); it is
never the 500 page. The button is a 44-point target with visible focus.

## 3. Save indicator

| Host | Container id | Placement |
|---|---|---|
| Plan | `#plan-save-indicator` | Plan `page_header` aside, before `#plan-summary`; fixed position, single instance |
| Exercise editor | `#exercise-save-indicator` | `.form-actions`, immediately after `#save-exercise` |
| Tempo log | `#tempo-log-save-indicator` | Inside `#tempo-log`, immediately after `#tempo-log-add` |
| Theme (011) | `#theme-save-status` | unchanged position; markup unified with this contract |

Container: `<div id="…" class="save-indicator" role="status" phx-update="ignore">`, empty when
idle. One line, text 14, items centered with an 8-point gap, wraps under 320.

| `data-state` | Content |
|---|---|
| `saving` | `<span class="save-spinner" aria-hidden="true">` (14-point ring: 2-point `border.default` ring, accent arc; static under reduced motion) + `<span>Saving…</span>` in `text.secondary` |
| `saved` | check icon (`aria-hidden`) + `<span>Saved</span>` in `text.success`; removed after exactly 3 s |
| `not-saved` | warning icon (`aria-hidden`) + `<span role="alert">Not saved. Your changes are still on screen.</span>` in `text.danger` + `<button type="button" id="<host>-save-retry" class="outline-button outline-button-danger">Try again</button>` |

Retry ids: `#plan-save-retry`, `#exercise-save-retry`, `#tempo-log-save-retry`,
`#theme-save-retry` (existing). Meaning never relies on color: each state has its own icon and
words.

## 4. Offline banner

```text
<header id="top-bar">…</header>
<div id="offline-banner" class="gr-container offline-banner" role="status" aria-live="polite"
     data-offline-context="practice|plan|general" phx-update="ignore" hidden>
  <svg class="offline-banner-icon" aria-hidden="true">…</svg>       ← offline icon, text.secondary
  <p class="offline-banner-text">
    <strong class="offline-banner-title"></strong>   ← weight 600; client fills t("offline.title")
    <span class="offline-banner-detail"></span>      ← client fills t("offline.text.<context>")
  </p>
  <span id="offline-pending" class="tag offline-pending" hidden></span>   ← client fills tn("offline.pending", n)
</div>
<main id="main">…
```

- Texts are never hard-coded in HEEx: the server renders the three text slots empty and
  `connection.ts` fills them from the client catalog `offline.*` keys (data-model.md §§ 2, 6).
- Rendered by `Layouts.frame/1` and `Layouts.public/1` (both have the top bar); the root layout's
  `#offline-indicator` is removed. `#server-error` stays in the root layout.
- Appearance: `bg.surface`, 1-point `border.neutral-emphasis`, `radius.md`, padding 12 × 16, text
  14, neutral (no danger/warning color), full container width, margin below before `<main>`
  content. Under 480 wide the tag wraps below the text.
- Tag: outline pill, padding 4 × 12, text 13 `text.secondary`, border `border.neutral-emphasis`;
  hidden at 0; text `offline.pending` plural.
- Context text: `offline.text.practice` | `offline.text.plan` | `offline.text.general`.
- No close button; appears/disappears within 1 s of the state change, no debounce.

## 5. Pending form

Applies to `.plan-block`, `.plan-day`, practice block rows (`#practice-blocks > li`), `.tempo-entry`
and the summary's tempo lines.

- Attribute `data-pending="true"` on the item.
- CSS: `border: 2px dashed var(--gr-color-border-neutral-emphasis)`; padding compensated so the
  outer size equals the normal item (no layout shift).
- Metadata: `<span class="pending-meta"> · not saved yet</span>` (`offline.item_pending`, the
  middle dot is a separator joined by the renderer, not concatenated translated fragments)
  appended to the item's metadata line (plan block: after the duration; day: after the day total;
  practice row: after the block meta; tempo token: after the bpm/date text).
- Removed when the server confirms. `dashed` appears in no other rule of `assets/css/app.css`.

## 6. Video that cannot play

Inside the existing `#<prefix>-video.clip-player-video.gr-media` (16:9, `bg.media`):

```text
<div id="<prefix>-failure" class="clip-failure">                   ← fills the 16:9 area
  <svg class="clip-failure-icon" aria-hidden="true">…</svg>
  <p id="<prefix>-failure-title" class="clip-failure-title" tabindex="-1">This video can't be played here.</p>
  <p id="<prefix>-failure-text" class="clip-failure-text">…reason…</p>        ← text.secondary (media scope)
  <button id="<prefix>-retry" …>Try again</button>                 ← only when failure = load
  <a id="<prefix>-open-youtube" href="https://www.youtube.com/watch?v=<id>&t=<start>s"
     target="_blank" rel="noopener noreferrer">Open on YouTube</a>
</div>
```

Reason key: `media.video.reason.<offline|removed|embedding|load>`. The announcement on failure
reads title + reason (polite, existing `announce`). The link is omitted only when `watchUrl`
returns `null` (invalid id).

## 7. Accessibility review checklist (PR review, Principle V)

- Every state works in dark and light; axe zero violations on: list skeleton, list failure, plan
  failure, session skeleton/failure, each indicator state, banner with tag, pending items, video
  failure.
- "Try again" buttons and the YouTube link: keyboard reachable, visible focus, ≥ 44-point target.
- Not saved announced immediately (`role="alert"`); Saving…/Saved/banner polite; skeleton shapes
  hidden from assistive technology; region busy with a name.
- Reduced motion: no spinner rotation, no transitions on the states.
- 320 and 1920 wide, pt-BR: no horizontal scroll; banner and indicator wrap.
