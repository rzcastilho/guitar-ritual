# Contract: Gallery screens

**Feature**: `011-ready-made-plans-gallery` | Decisions: research R-11 – R-14, R-16

All screens start with `<Layouts.app flash={@flash} current_scope={@current_scope} …>`, sit in
`live_session :frame` behind `:require_authenticated` (signed out → redirect to sign in with
`return_to`, no gallery markup rendered), and use only catalog strings. Plan and template text is
untrusted: rendered with HEEx escaping only, marked `data-user-data`, never in `aria-label`
attributes built with `raw`.

## 1. Routes

| Path | LiveView / action | Address params |
|---|---|---|
| `/gallery` | `GalleryLive` `:index` | `q`, `level`, `topic` (all optional) |
| `/gallery/plans/:key` | `GalleryPlanLive` `:show` | `q`, `level`, `topic` (carried for "Back") |
| `/gallery/plans/:key/exercises/:template_key` | `GalleryPlanLive` `:exercise` | same |

Main menu: new item "Galeria" (`menu.gallery`) after Exercises, `aria-current="page"` on all three
routes.

## 2. Gallery list (`GalleryLive`)

```text
h1#gallery-heading
section#gallery-team (aria-labelledby="gallery-team-heading")
  h2#gallery-team-heading                         "Do time" (gallery.team.heading)
  form#gallery-filters  phx-change="filter" phx-submit="filter"
    input#gallery-q  type=search name=q  phx-debounce="300"  (label: gallery.search.label)
    select#gallery-level name=level  (All | Iniciante | Intermediário | Avançado)
    select#gallery-topic name=topic  (All | 8 topics)
  p#gallery-count role=status aria-live=polite     "N planos" (gallery.count, plural)
  ul#gallery-plans phx-update="stream"
    li#gallery_plans-<uuid> class="gallery-card"
      a#gallery-plan-link-<key> href="/gallery/plans/<key>?<list query>"
        h3 [data-role=title][data-user-data]        title (wraps; line-clamped at 2 lines)
        p  [data-role=author]                        "Do time" (gallery.author.team)
        p  [data-role=level]                         level label (text, not colour)
        ul [data-role=topics]                        topic labels
        p  [data-role=totals]                        "4 dias por semana · 80 min por semana"
  button#gallery-show-more phx-click="show_more"   only when shown < count
  div#gallery-no-results                           when count == 0 and any_plans?
    p "Nenhum plano encontrado…"  button#gallery-clear-filters phx-click="clear_filters"
  div#gallery-empty                                when no listed plan exists at all
  div#gallery-load-error role=alert                when the query fails: message + a#gallery-retry (same address)
```

Events (the only ones handled; any other event is ignored, no data change):

| Event | Params | Effect |
|---|---|---|
| `filter` | `q`, `level`, `topic` | `push_patch` to `/gallery?…` (empty values omitted); `handle_params` resets the stream (`reset: true`), count and offset |
| `clear_filters` | — | `push_patch` to `/gallery` |
| `show_more` | — | appends the next 20 (`stream_insert … at: -1`), offset += 20 |

`handle_params` restores `q`, `level`, `topic` from the address into the form (FR-012); reload and
browser Back give the same results.

## 3. Plan view (`GalleryPlanLive` `:show`)

```text
nav: a#gallery-back href="/gallery?<list query>"              "Voltar para a galeria"
article#gallery-plan
  h1#gallery-plan-title [data-user-data]
  p#gallery-plan-author                                         "Do time"
  p#gallery-plan-level ; ul#gallery-plan-topics
  p#gallery-plan-description [data-user-data] (white-space: pre-line; omitted when empty)
  p#gallery-plan-totals    "4 dias com estudo · Total da semana: 1 h 20 min"
  ol#gallery-week
    li#gallery-day-<1..7> (aria-labelledby="gallery-day-<n>-heading")
      h2#gallery-day-<n>-heading  day name
      p#gallery-day-<n>-total     "45 min" / "1 h 20 min"   (omitted on rest days)
      p#gallery-day-<n>-rest      "Descanso"                (only on rest days)
      ol
        li#gallery-block-<n>-<position>
          a#gallery-block-<n>-<position>-open href="/gallery/plans/<key>/exercises/<template key>?<list query>"
             exercise name [data-user-data], category badge (text), "15 min", "60–90 bpm", "Metrônomo" when set
```

No button, form or event that edits, saves, deletes or copies (FR-011). Hand-built events are
ignored.

## 4. Exercise view (`GalleryPlanLive` `:exercise`)

```text
article#gallery-exercise
  h1#gallery-exercise-name [data-user-data]
  p#gallery-exercise-category     category badge (009)
  p#gallery-exercise-duration     "10 min" (exercise.duration_minutes)
  p#gallery-exercise-tempos       "60–100 bpm" (exercise.tempo_range)
  p#gallery-exercise-material     "Apenas instruções" (exercise.material.instructions_only)
  h2 + div#gallery-exercise-instructions [data-user-data] (pre-line; empty → exercise.template.no_instructions)
  a#gallery-exercise-back href="/gallery/plans/<key>?<list query>"   "Voltar ao plano"
```

No clip list, no player, no `#template-customize`, no add-to-plan, edit, save or delete.

## 5. Unavailable state (both actions)

Unknown key, invalid key, unlisted plan, or a template not referenced by the plan:

```text
section#gallery-unavailable role=status
  h1 "Este plano não está mais disponível"
  p  what to do (gallery.unavailable.body)
  a#gallery-unavailable-back href="/gallery?<list query>"
```

HTTP status of the dead render is 200 (a LiveView state, as 009's not-found handling for templates
is not reused here because the spec requires a path back to the list).

## 6. Plan screen empty state (changed, `PlanComponents.empty_state/1`)

```text
section#plan-empty
  h2#plan-empty-heading ; p (body text updated to mention both paths)
  a#plan-empty-gallery href="/gallery#gallery-team" class="primary-button"   "Escolher um plano pronto"
  button#create-plan (unchanged event, request id and behavior)              "Criar plano vazio"
```

Rendered only when the user has no plan (unchanged condition).

## 7. Catalog keys (Gettext, `pt_BR` values shipped; `en` entries added with English text, `default.pot` updated)

`menu.gallery`, `page_title.gallery`, `page_title.gallery_plan`, `gallery.heading`,
`gallery.team.heading`, `gallery.author.team`, `gallery.search.label`,
`gallery.search.placeholder`, `gallery.filter.level`, `gallery.filter.topic`, `gallery.filter.all`,
`gallery.level.beginner`, `gallery.level.intermediate`, `gallery.level.advanced`,
`gallery.topic.technique`, `gallery.topic.scales`, `gallery.topic.chords`, `gallery.topic.rhythm`,
`gallery.topic.improvisation`, `gallery.topic.music_theory`, `gallery.topic.ear_training`,
`gallery.topic.repertoire`, `gallery.count` (plural), `gallery.card.days_per_week` (plural),
`gallery.card.minutes_per_week` (plural), `gallery.card.totals`, `gallery.show_more`, `gallery.no_results.body`,
`gallery.clear_filters`, `gallery.empty.heading`, `gallery.empty.body`, `gallery.load_error`,
`gallery.retry`, `gallery.back`, `gallery.plan.study_days` (plural), `gallery.plan.week_total`,
`gallery.exercise.back`, `gallery.unavailable.heading`, `gallery.unavailable.body`,
`gallery.unavailable.back`, `plan.empty.pick_ready_made`, `plan.minutes`, `plan.hours`,
`plan.hours_minutes` (server copies of the client keys, if absent). Changed values:
`plan.empty.body`, `plan.create` ("Criar plano vazio"). The catalog coverage test lists every key.

## 8. Accessibility and layout (FR-024)

- Every link/button/select/input has an accessible name; cards are one link each whose name
  includes the title; focus ring visible (existing focus styles).
- Count is a polite live region updated on every filter/search change; level and topics are text.
- Touch targets ≥ 44 px (filters, cards, Show more, Clear filters, Back links).
- Layout: single column at 320 px, card grid from `sm`, max 1920 px; long titles wrap and are
  clamped on cards (`overflow-wrap: anywhere`), full in the plan view.
- Transitions (card hover lift) disabled under `prefers-reduced-motion: reduce`.
- Contrast ≥ 4.5:1 checked by axe in Playwright.
