# Research: Export my data

**Feature**: 035-export-data | **Date**: 2026-12-12 | **Plan**: [plan.md](plan.md)

Every decision below was made from the spec's clarifications, constitution v1.5.0 and the
code as it stands on `feature/035-export-data`. The Technical Context has no open questions.

---

## R-01 Delivery mechanism: an authenticated `POST` download fetched by a client hook

**Decision**: The export screen is a LiveView at `GET /account/export`. Its only action is a
real `<form method="post" action="/account/export">` that carries the CSRF token. A small
TypeScript hook (`DataExport`) intercepts the submit. It calls `fetch` with `POST` and the
`x-csrf-token` header, receives the JSON body with
`Content-Disposition: attachment; filename="fretmonk-data-YYYY-MM-DD.json"`, turns it into a
`Blob` and saves it through a temporary object URL and an `<a download>` click, then revokes
the URL. `FretmonkWeb.DataExportController.create/2` builds the document in the request
process from `conn.assigns.current_scope` and sends it with `Cache-Control: no-store`.

**Rationale**:
- FR-021: nothing is stored on the server, nothing is emailed, and there is no reusable link.
  A `POST` that needs the session cookie and a CSRF token cannot be bookmarked, shared,
  prefetched or replayed from another site.
- FR-011 and FR-012: the request carries no identifier. The owner comes only from the session
  scope (Principle II), so changing the address or the body cannot reach another user.
- FR-013 and FR-014: the hook knows when the request starts, succeeds, fails or cannot be
  sent, so it can show the busy, failure and offline states without leaving the page.
- Progressive enhancement: without JavaScript the same form posts natively and the browser
  saves the attachment.

**Alternatives considered**:
- *LiveView `handle_event` + `push_event` carrying the JSON.* Rejected. A large library
  (SC-003: 500 exercises with tablature of up to 1,536 notes each) would put megabytes through
  the LiveView process and the websocket, and the diff would keep a copy in memory.
- *A plain `GET /account/export.json` link.* Rejected. A GET can be prefetched, cached, shared
  and reopened, which goes against FR-003 ("not generated merely by opening") and FR-021.
- *Oban job + stored file + emailed link.* Rejected. FR-021 forbids it, and Principle VI
  rules out the extra machinery at the target scale.
- *Native form post only, with no hook.* Rejected. A failure would navigate away from the
  screen (FR-013 retry), and there would be no busy or offline state (FR-014).

## R-02 Signed-out and expired-session handling

**Decision**: `GET /account/export` goes through the existing `[:browser, :require_authenticated]`
pipelines and the `:frame` live_session (`on_mount {UserAuth, :require_authenticated}`), so a
signed-out visitor is sent to `/sign-in` with `return_to=/account/export`. `POST /account/export`
goes through a new `:export_download` pipeline. It does `accepts ["json"]`, `fetch_session`,
`protect_from_forgery`, `fetch_current_scope` and `put_locale`, which is the same shape as the
existing `:practice_json` pipeline, and the controller itself answers `401` with an empty JSON
body when the scope is `nil`. On a `401` the hook navigates to
`/sign-in?return_to=/account/export`, so the user is asked to sign in again and no data is
delivered.

**Rationale**: A `302` to the sign-in page would be followed silently by `fetch` and look like
a broken download. An explicit `401` lets the hook react correctly, and this is the pattern
`PracticeFactController` already uses (contracts/practice-protocol.md § 2 of 016).

**Alternatives considered**: Reusing the `:practice_json` pipeline. Rejected: its name and
comment are about the practice outbox, and a dedicated pipeline keeps the router readable at
the cost of five lines.

## R-03 Document construction: a pure builder over one read per section

**Decision**: There is a new context, `Fretmonk.DataExport`, with:

- `build(%Scope{}, now :: DateTime.t()) :: {:ok, map_document} | {:error, :unavailable}`. It
  reads everything inside one `Repo.transaction` with `isolation: :repeatable_read` and
  `read_only`, so the snapshot is consistent and no write is possible (FR-017).
- `encode(document) :: iodata`. Calls `Jason.encode_to_iodata!(document, pretty: true)`. Each
  object is a `Jason.OrderedObject`, so keys come out in the order the contract fixes
  (FR-019: `format_version` first, then `generated_at`, then the five sections). Jason's
  pretty printer indents with 2 spaces by default (FR-004). Jason escapes only what JSON
  requires and leaves accents and emoji as UTF-8 (`escape: :json` default).
- `filename(now) :: String.t()`. Returns `"fretmonk-data-" <> Date.to_iso8601(DateTime.to_date(now)) <> ".json"`
  in UTC (FR-018).

Queries (all filtered by `user_id == ^scope.user.id`):

| Section | Query |
|---|---|
| account | `scope.user` (already loaded) |
| exercises | `Exercise` where `user_id == ^id`, `preload: [:clips, :audio_items]` (ordered by `position` through `preload_order`), ordered by `name_key, inserted_at, id` like `Exercises.list_exercises/2` |
| plans | `Plan` where `user_id == ^id`, preload `blocks` ordered by `day, position`, each with `exercise` (only `id, user_id, team_key, name`). Template names go through `Templates.localize/3` in the user's content language |
| tempo_log | `TempoEntry` where `user_id == ^id and is_nil(deleted_at)`, ordered by `logged_at, inserted_at` |
| sessions | `CompletedSession` where `user_id == ^id`, left join `Plan` for `name`, ordered by `date, inserted_at` |

**Rationale**: Five queries, no N+1 (clips and audio come through two preload queries), and a
consistent snapshot. At SC-003 volumes (500 exercises, 5 years of daily sessions, about 1,800
rows) this takes well under a second and a few MB of memory in one short-lived request
process. Keeping the builder pure (scope + clock in, map out) makes it easy to test with
ExUnit.

**Alternatives considered**:
- *`Repo.stream` + chunked response.* Rejected as premature. It needs the transaction held
  open while sending, and pretty JSON across chunks complicates encoding. The target scale
  does not need it (Principle VI).
- *Reusing `Exercises.list_exercises/2`.* Rejected. It returns count fields, not the material,
  and adding preload options to a list query used by the library screen would affect that
  screen.
- *Elixir's built-in `JSON` module.* Rejected. It has no pretty-printing or ordered-object
  support. Jason 1.4.5 is already a dependency.

## R-04 Which exercises are "owned"

**Decision**: Only rows with `exercises.user_id == scope.user.id`. Team templates
(`user_id IS NULL`, `team_key` set) are never in `exercises`, whether or not they are
`listed`. A user's copy of a template is its own row (with `template_id` and/or
`source_title`/`source_author`), so it is exported. A plan block whose exercise is a
template the user has not copied is exported with `exercise_name` (localized to the user's
content language as the Plan screen shows it) and `exercise_id: null`, and none of that
template's material is exported (spec edge case, FR-006, FR-016).

**Rationale**: This matches `Exercises.owned/1` and the spec's ownership rule. Templates are
team content, not the user's data.

## R-05 Origin attribution

**Decision**: `origin` on an exercise or plan is `null` for own content. For a copy it is
`{ "title": source_title, "author": <author as shown> }`. The stored author is a code
(`"team"`), and the product shows it through the catalog text `gallery.author.team`
("Fretmonk team" / "Time Fretmonk", as in `PlansLive.author/1`). The export writes the text
the product shows, rendered in the account language at generation time, through the same
helper. Any other stored author value is written as stored. Plans also carry
`origin_kind: "own" | "gallery"` from `plans.origin`.

**Rationale**: The spec asks for the origin "title and author as shown in the product". The
author value is display text, not a coded value, so it follows the account language. Like
the rest of user-visible text, it is not an English code. No other user's identifier exists
on these rows (FR-016).

**Alternatives considered**: Exporting the raw `"team"` code. Rejected because it is not "as
shown". Exporting `source_key`. Rejected because it is an internal key that the user never
sees.

## R-06 Coded values and addresses

**Decision**: Coded values are written as their stored English atoms. These are `category`
(`warm_up` … `ear_training`), `tuning` (`standard`, `drop_d`, `half_step_down`), `tools`
(`metronome`, `tuner`, `fretboard_scales`, `recorder`), audio `kind` (`backing`,
`reference`), `theme` (`system`, `dark`, `light`), `provider` (`google`) and plan
`origin_kind`. Weekdays use the ISO number 1–7 (Monday = 1, as `Plans.Day` stores it) plus
an English `weekday_name` code (`monday` … `sunday`) so the file reads on its own. Video
clip addresses are written as the full watch URL from `YoutubeLink.watch_url/1`
(`https://www.youtube.com/watch?v=<id>`), because the product stores only the video id.
Audio addresses are written as stored. The fretboard configuration is the stored JSON map,
copied as it is (its keys are already English: `mode`, `root`, `scale`, …), or `null`.

**Rationale**: FR-004 says coded values are stable English codes regardless of interface
language. A bare video id would not be a usable "video address" (FR-006).

## R-07 Timestamps, dates and the account language

**Decision**: Every `utc_datetime`/`utc_datetime_usec` value is written with
`DateTime.to_iso8601/1` after truncating to seconds (`2026-12-12T14:03:22Z`). Every `date`
is written with `Date.to_iso8601/1`. `generated_at` comes from `Fretmonk.Clock` so tests can
fix it. `account.language` is `users.locale` as stored (`pt-BR` / `en-US`).

**Rationale**: FR-019. Truncating to seconds avoids microseconds that the user never sees.

## R-08 Busy, failure and offline states on the screen

**Decision**: The server renders every text the hook may show, with gettext keys under
`account.export.*`: the action label, the busy label, the polite announcement texts (busy,
done), the failure notice (title, body and a "Try again" button) and the offline notice. They
are rendered as `hidden` elements or `data-*` attributes, so all text stays in the server
catalog and follows a language switch on rejoin (034 R-05). The hook owns only state
attributes (`hidden`, `disabled`, `aria-busy`, `aria-disabled`, `data-export-state`). Those
elements carry `phx-mounted={JS.ignore_attributes([...])}` (LiveView ≥ 1.1, installed
1.2.16), so server patches keep the hook's state while still updating the text. The states
are:

| State | Trigger | Screen |
|---|---|---|
| `idle` | mount, success, reconnect | action enabled; no notice |
| `busy` | submit while idle and online | action `aria-busy="true"`, `aria-disabled="true"`, spinner and busy label (04 § 3.1 save indicator ring); live region says "Preparing your file…"; further submits are ignored (FR-014) |
| `failed` | network error, any status other than 200 and 401, or a body that cannot be read | failure notice (02 § 8, danger notice) with "Try again"; `role="alert"`; the action stays enabled; a retry clears the notice and goes to `busy` (FR-013) |
| `offline` | `navigator.onLine === false`, the window `offline` event, or the LiveView socket `disconnected()` | action disabled; neutral offline notice "Exporting needs a connection…" (04 § 3.2 voice); back to `idle` (or `failed` if that was the state) on `online` / `reconnected()` |
| signed out | response `401` | `window.location.assign("/sign-in?return_to=%2Faccount%2Fexport")` |

On success the live region says "Your file is ready." and the hook returns to `idle`.

**Rationale**: Keeps a single catalog per side (Principle V). Uses the constitution's required
`disconnected`/`reconnected` callbacks. Avoids `phx-update="ignore"`, which would freeze the
texts on a language switch.

**Alternatives considered**: Client-catalog texts rendered by the hook. Rejected because it
duplicates strings that the LiveView already renders. A server-driven state through
`pushEvent`. Rejected because the server cannot see the fetch outcome or the offline state.

## R-09 Failure injection for tests (US3)

**Decision**: A new `:data_export` key in the existing
`Fretmonk.Exercises.FaultInjection` (`fail_next!/2` per user id, a no-op outside test/e2e
builds). `DataExport.build/2` calls `FaultInjection.maybe_fail!(:data_export, user_id)` and
the controller turns the raise into `500` with `{"status":"unavailable"}`.
`DBConnection.ConnectionError` and `Postgrex.Error` are handled the same way. The e2e seam is
`POST /__test__/account/fail-next-export` in `TestSupportController`, following the
existing `fail-next-*` routes.

**Rationale**: This reuses the established seam pattern. The error is logged with `user_id`
only, never the payload (Principle IV).

## R-10 Account menu entry and screen composition

**Decision**: The account menu panel gets an "Export my data" full-width outline link-button
(`<.link navigate={~p"/account/export"} id="account-export-link" class="outline-button">`)
placed above the sign-out form, as 02 § 6.3 specifies ("actions as full-width outline
buttons"). The export screen has no picture. Its composition is recorded in `06-screens.md`
§ 2 (new registry row "Export my data") and § 8:

- Page header (02 § 7): back link (02 § 6.4) to `/plan` "Back to plan", `h1` "Export my data",
  subtitle with one sentence about the purpose (a copy of your data, LGPD).
- "What the file contains" card (02 § 5): a list of the five sections in plain words
  (account details; exercises with their material; plans with blocks and notes; tempo log;
  completed sessions).
- "What is not included" card: Recorder recordings stay on your device and are never sent;
  plus sign-in security data and internal records (FR-002, FR-020).
- Action row: the primary button "Export my data" (the page's only accent fill, 02 § 1.4),
  the status line, the live region and the failure and offline notices.
- One column at all widths, capped at `size.text-measure`, inside the app container. It works
  at 320 points (Principle V).

**Rationale**: SC-001 (account menu, then the export link, then the action: 3
interactions). Principle VIII requires a screen with no picture to have its composition
recorded in 06.

## R-11 Logging and measurement

**Decision**: The controller logs one `info` line `data_export generated user_id=… bytes=…
ms=…` (or `failed reason=…`) through the existing `Logger` metadata conventions. No usage
event is recorded, and the file content is never logged.

**Rationale**: Principle IV: usage measurement must not contain content. A count-only event
was considered and left out because the spec asks for none.

## R-12 Test strategy

**Decision**:
- ExUnit `test/fretmonk/data_export_test.exs` covers: the full document for a seeded user
  (40 exercises with every kind of material, 3 plans, tempo entries including a deleted one,
  sessions including one whose plan was deleted); the empty user; key order; ISO formats;
  ownership (user A's rows never appear in user B's document, including a shared template
  used in both plans); exclusions (no `provider_uid`, sessions tokens, plan changes, usage
  events, day state); FR-017 (row counts and `updated_at` unchanged after build); and the
  SC-003 volume (500 exercises + 1,825 sessions built in under 30 s, asserted with a generous
  bound).
- ExUnit `test/fretmonk_web/controllers/data_export_controller_test.exs` covers: 200 with
  headers (content type, disposition filename, `no-store`), 401 when signed out, 403 without
  CSRF, no identifier accepted (extra params ignored), injected failure gives 500, and a GET
  on the POST path does not download.
- LiveView `test/fretmonk_web/live/data_export_live_test.exs` covers: element ids present,
  signed-out redirect, and texts in both languages. A test checks that the account menu has
  `#account-export-link`.
- Vitest `assets/test/data_export.test.ts` covers the hook state machine with a fake `fetch`:
  success, double submit, failure then retry, offline then online, and 401 navigation.
- Playwright `e2e/tests/data-export.spec.ts` covers US1–US4 end to end, with the download
  captured through `page.waitForEvent("download")` and parsed, plus a layout check at 320 and
  1440. `/account/export` is added to `e2e/support/screens.ts`, the conformance audit routes
  and the registry test (Principle VIII rules 1 and 2).

**Rationale**: The constitution requires automated tests for server domain logic and
automation of everything that can be automated. The comparison at 1440 against the recorded
composition stays in "Pre-merge manual verification".
