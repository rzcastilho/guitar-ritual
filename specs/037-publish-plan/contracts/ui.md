# Contract: screens, routes and events (037)

All routes require a signed-in user (`:require_authenticated`); signed-out visitors are sent to
sign-in. Key DOM ids below are the test contract (ExUnit `element/2`, Playwright locators).

## 1. Routes

| Route | LiveView / action | Live session | Registry row (06-screens.md §2) |
|---|---|---|---|
| `/plan/:id/publish` | `PublishPlanLive` `:new` | `:plan` | new row "Publish plan" (no picture; composition in §8) |
| `/gallery?source=team\|community&q=&level=&topic=` | `GalleryLive` `:index` | `:frame` | existing "Gallery" row, deviations updated |
| `/gallery/publications/:id` | `GalleryPlanLive` `:publication` | `:frame` | added to the "Published plan" row |
| `/gallery/publications/:id/exercises/:ref` | `GalleryPlanLive` `:publication_exercise` | `:frame` | added to the "Gallery exercise" row |

Each new route is added to `e2e/support/screens.ts` (registry test) and to the runtime
conformance audit (`e2e/support/conformance.ts`) at 1440 and 320, both themes.

## 2. Plan screen (`/plan/:id`, picture `plan.png`, 03 §1–4, 02 §1.1, §6.5, §11)

In `plan_header/1` aside, after the stats:

| State | Element | Id |
|---|---|---|
| has blocks, not published | secondary link-button "Publish to gallery" → `/plan/:id/publish` | `#plan-publish` |
| no blocks | same button `disabled`, `aria-describedby="plan-publish-hint"`; sentence "Add at least one block to publish this plan." | `#plan-publish`, `#plan-publish-hint` |
| published | outline tag "Published in the gallery" + text link "View in the gallery" → `/gallery/publications/:pid` | `#plan-published`, `#plan-published-link` |
| just published | `#plan-action-status` "Your plan is live in the gallery." | existing |

Community copies: `#plan-origin` reads "Copied from “title” by <author name>".

## 3. Publish page (`/plan/:id/publish`)

Composition: page header (back link "Back to the plan" → `/plan/:id`, `h1` "Publish “<plan
name>” to the gallery", subtitle "Anyone signed in to Fretmonk will be able to see and copy this
plan."), then the step content. Built from 03 §24 (publish panel), 03 §21 and §1 (week, read
only), 02 §2.1 (toggle chips), §3 (text field), §5 (card and well), §6.4 (back link), §7 (page
header), §8 (notices).

### Step `:form`

`<.form for={@form} id="publish-form" phx-change="validate" phx-submit="preview">`

| Field | Id | Input |
|---|---|---|
| Title | `#publish-title` | `<.input type="text">`, large field |
| Description | `#publish-description` | `<.input type="textarea">` + hint |
| Level | `#publish-level` (fieldset) | three radio chips `#publish-level-<value>` |
| Topics | `#publish-topics` (fieldset) | eight checkbox chips `#publish-topic-<value>` in `Topic.values/0` order |

- Two wells, always visible: `#publish-public` ("Becomes public": the week with all blocks; the
  complete exercises: instructions, tablature and fretboard; video and audio links; your display
  name) and `#publish-private` ("Stays private": block notes; tempo history and sessions;
  recordings; your email).
- `#publish-terms`: "You are responsible for the content and links you publish." + link to
  `/terms` (`#publish-terms-link`).
- Actions: `#publish-cancel` (outline link to `/plan/:id`), `#publish-continue` (secondary submit
  "Continue to preview").
- Errors: field-level messages under each field; tampered level/topic values show
  `publish.error.level_invalid` / `publish.error.topics_invalid`.

### Step `:preview`

- `#publish-preview` containing: title, "by <display name>", load ("4 days · 180 min a week"
  via `GalleryComponents.load/2`), tags, description; the read-only week (`#gallery-week`
  component) and the exercises list with complete material (instructions, video links, audio
  links, tablature, fretboard) using the 033 read-only material rows.
- `#publish-not-published`: "Block notes, tempo history, recordings and your email are not
  published."
- Actions: `#publish-back` (outline, "Back to edit", keeps values), `#publish-confirm` (primary,
  "Publish to the gallery", `phx-disable-with`). The confirm event carries `request_id` (assigned
  at mount) and `digest`.
- `#publish-error` (`role="alert"`, above the actions) for refusals: no blocks, invalid media
  naming the exercise, rate limit with wait time, already published (with link), failure.
- `#publish-changed` (`role="status"`): "This plan changed since the preview. Check the updated
  preview and confirm again." shown with the refreshed preview.

### Events

| Event | Params | Effect |
|---|---|---|
| `validate` | `%{"publish_form" => …}` | re-validates, `action: :validate` |
| `preview` | `%{"publish_form" => …}` | `Publications.preview/3`; to `:preview` or stays on `:form` with errors |
| `back` | — | to `:form`, values kept |
| `confirm` | `%{"digest" => d}` (request id from assigns) | `Publications.publish/4`; on success `redirect/2` (full page load, like every exit of the `:plan` session) to `/plan/:id` with the status |
| anything else | — | ignored |

Foreign or missing plan id: redirect to `/plan` with the existing "plan not found" flash; nothing
written. A plan that is already published: redirect to `/plan/:id` (the mark is shown there).

## 4. Gallery (`/gallery`, picture `gallery.png`, 03 §20, 02 §2.3)

- `#gallery-source`: rectangular segmented control, three options `#gallery-source-all`,
  `#gallery-source-team`, `#gallery-source-community`, selected state per 02 §2; part of
  `#gallery-filters` so `phx-change="filter"` patches the address.
- Cards (`.plan_card`): community cards link to `/gallery/publications/:id?<filters>`; author line
  "by <display name>" (`gallery.author.by`), team cards keep "Fretmonk team"; own publications
  show the outline tag `[data-own]` "Yours" next to the author line.
- Count, empty and no-result states unchanged; `any_plans?` counts both sources.

## 5. Publication detail (`/gallery/publications/:id`, picture `published-plan.png`, 03 §21)

- Same `week/1` component and ids as team plans (`#gallery-plan`, `#gallery-plan-title`,
  `#gallery-week`, `#gallery-exercises`, `#gallery-copy`, …).
- Header meta "by <display name> · <load>"; "Yours" tag `#gallery-plan-own` when own.
- Copy events `copy`, `copy_again`, `cancel_copy`, `activate_copy`, `not_now` behave exactly as for
  team plans, calling `Plans.copy_publication/4`.
- Missing, malformed or erased id: existing `unavailable/1` ("plan not available").

## 6. Publication exercise (`/gallery/publications/:id/exercises/:ref`)

`exercise_view/1` with the frozen exercise: summary, instructions (plain text), material card
(videos, audio, tablature, fretboard), back link to the publication.
