# Implementation Plan: Material Support in Templates

**Branch**: `feature/033-add-material-support-to-templates` | **Date**: 2026-12-12 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/033-add-material-support-to-templates/spec.md` (GitHub issue #62, seed 030)

## Summary

Team template items gain optional `clips`, `audio_items`, `tablature`, `fretboard` and
`tuning`, accepted by `PUT /team/templates` and the `templates` section of `PUT /team/content`.
They are validated with the **same rules as an own exercise** by reusing the existing schema
changesets and decoders behind a new JSON-shape layer (`Fretmonk.Templates.MaterialInput`),
reported as one `key/index/field/code/message` error per problem, stored with full replacement in
the same transaction and row locks as texts, and included in change detection through a
normalized comparison (`Fretmonk.Templates.Material`). **No migration**: templates are
`exercises` rows that can already hold all four kinds of material.

Verification of the spec's open items (research R-01) found three gaps, now in scope:
(1) **Customize** (`/exercises/new?template=`) does not carry material into the draft;
(2) the **library template view** and the **gallery exercise view** do not show material
(only a material line in the gallery); (3) the **413** answer does not name the limit and the
push commands do not print it. Already working, covered by new tests only: the plan copy copies
all material; practice of a block pointing at a template already gets the template's material.

Read-only display uses one new component, `material_view/1`, built from the existing clip and
audio rows (new documented `read_only` variant) and the session renderers of the tablature and
fretboard (new external hook `MaterialView`). Starter data gains a tablature and a diagram; the
team guide documents the fields, limits, codes, full-replacement rule and body limit.

**Assumptions recorded** (headless, no question asked): a `tablature`/`fretboard` given as a
string (including the editor's `"blank"`) is invalid — only object or `null` (rejected
alternative: accept `"blank"` as none, which the spec does not list); when `clips` exceeds 20
entries, the first 20 entries are still checked so US1-5's three errors appear together; the
413 JSON body is returned when the client asks for JSON (`accept: application/json`, sent by
both Mix tasks and shown in the guide's `curl`) — rejected alternative: a team-path plug that
pre-checks `content-length`, which misses chunked bodies.

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (pinned in `mise.toml`); TypeScript for the client hook; Node 24.23 (`mise.toml`)

**Primary Dependencies**: Phoenix 1.8, Phoenix LiveView, Ecto/Postgrex, Jason, Req (Mix push tasks), Gettext; Oban present but not used by this feature; Vitest (client tests); Playwright 1.65.2 (`@playwright/test` pinned to the image version)

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, `localhost:5432`, `pg_isready` healthcheck, `docker compose up --wait`); existing tables `exercises`, `video_clips`, `audio_items`, `exercise_template_texts`, `template_changes`; no migration

**Testing**: ExUnit (contexts, controllers, LiveView, Mix tasks with `Req.Test`), Vitest (`assets/test/`), Playwright (`e2e/tests/`); `mix precommit` before done

**Target Platform**: Linux server (one Phoenix node, Fly.io), evergreen browsers 320–1920 points wide

**Project Type**: Phoenix web application (server contexts + LiveView + TypeScript hooks)

**Performance Goals**: a 200-template batch with full material (SC-006, ≈ 573 KB) validated and applied in one request; read-only views load material with at most two extra grouped queries (no N+1)

**Constraints**: request body ≤ 1 000 000 bytes and ≤ 200 templates (unchanged); all-or-nothing per request; practice never stalls on media failure (Principle I); untrusted names/links rendered as text, audio `https` only (Principle IV)

**Scale/Scope**: target scale of the constitution (one node, ≤ 1 000 users); per template ≤ 20 clips, ≤ 20 audio items, ≤ 16 measures; 2 screens changed, 0 new routes, 0 new tables

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-checked after Phase 1 design — still passing.*

- [x] **I. Practice never stalls** — practice of a template block uses the unchanged own-exercise payload and players, so video/audio failures keep their existing non-blocking handling; the read-only `MaterialView` hook catches render errors and shows a catalog message without codes.
- [x] **II. Server as source of truth, owner checks** — material is stored server-side on the template row; only team-authenticated requests write it; user reads go through `get_visible_template`/listed gallery plans, and copies are separate user-owned rows (FR-008).
- [x] **III. Timing and audio accuracy** — no timing code changes; clip start/stop/loop and audio playback reuse the existing players whose Principle III verification already exists. N/A for new measurements.
- [x] **IV. Privacy and untrusted content** — clip/audio names, links and diagram names rendered as text (`data-user-data`), audio links validated `https` ≤ 2 048 chars by `AudioLink`, API messages never echo submitted values; no recordings or user data involved.
- [x] **V. Accessible and bilingual** — read-only rows keep the existing accessible names; the tablature is an image with a text description (03 § 13.6); new strings go to the PT and EN Gettext catalogs (and the client catalog for the hook's failure line); Playwright a11y/layout specs cover 320–1440.
- [x] **VI. Agnostic spec, simplest solution** — spec stays technology-free; no migration, no new table, limits unchanged; reuse of existing changesets rather than a parallel rule set.
- [x] **VII. Autonomous development** — produced by the autonomous pipeline; every rule here is checkable from spec/plan/tasks; human-only checks go to "Pre-merge manual verification".
- [x] **VIII. Design system conformance** — screens and pictures named below; the read-only row is documented as a variant in `03-domain-components.md` § 15; compositions recorded in `06-screens.md` § 8; media times use the existing server formatter (`clip_interval`/`ClipTime`) and client `media_time.ts`; no raw values outside `tokens.css`; no new routes, so the registry is unchanged, and both changed routes already sit in the runtime conformance audit (`e2e/tests/gallery-conformance-audit.spec.ts`), which must stay green with material present.
- [x] **Technology Stack** — Elixir/Phoenix contexts (`Templates`, `TeamContent`, `Exercises`, `Gallery`, `Plans`), PostgreSQL, LiveView screens, TypeScript hook with `phx-update="ignore"`, music rendering from the existing shared modules; no new dependency.
- [x] **Repository language** — all artifacts in en-US; UI strings only in catalogs.
- [x] **Quality gates** — server logic covered by ExUnit, client hook by Vitest, flows by Playwright; the 1440/320 picture comparison and production walk are listed as pre-merge manual verification, not tasks.

### Screens touched (Principle VIII, workflow rule)

| Screen (route) | Picture | Builds from |
|---|---|---|
| Exercise editor — read-only template view (`/exercises/:id` of a template) | `docs/system-design/screens/exercise-editor.png` (registry row "Exercise editor") | `02-components.md` § 1 (buttons), § 2 (chips, as static text), § 6.4 (back link); `03-domain-components.md` § 13 (tablature, session density), § 11 (fretboard), § 14/14.1 (clip and audio preview players), § 15 (clip and audio rows, new read-only variant); `04-patterns.md` § 1 (layout), § 4 (accessibility), § 5.3 (media time formats) |
| Exercise editor — Customize draft (`/exercises/new?template=`) | `exercise-editor.png` | unchanged components (03 § 11, 13, 15); only the draft's initial content changes |
| Gallery exercise (`/gallery/plans/:key/exercises/:template_key`) | none — composition in `06-screens.md` § 8, updated by this feature | `03-domain-components.md` § 21 and the same sections as the template view |
| Practice (`/practice`) | `session.png` | unchanged (03 § 5, 13, 14, 14.1); verified only |

## Project Structure

### Documentation (this feature)

```text
specs/033-add-material-support-to-templates/
├── plan.md              # This file
├── research.md          # Phase 0: R-01…R-11
├── data-model.md        # Phase 1: fields, comparable material, error table
├── quickstart.md        # Phase 1: validation run guide
├── contracts/
│   ├── team-api-material.md   # team API delta (fields, 422 codes, 413 body, Mix tasks)
│   └── ui-material-views.md   # material_view component, two views, Customize, practice
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── templates.ex                     # apply_item: write material, replace_material/2, unchanged?/2 with Material
├── templates/
│   ├── input.ex                     # @item_fields + 5 fields; calls MaterialInput
│   ├── material_input.ex            # NEW: shape checks + reuse of own-exercise rules → codes/paths
│   └── material.ex                  # NEW: comparable normalized material (from_exercise/from_input)
├── team_content.ex                  # unchanged logic; parity covered by tests
├── exercises.ex                     # get_library_item/get_visible_template_with_material preload clips+audio
├── exercises/exercise.ex            # template_changeset casts tuning, tab_*, fretboard; puts tab_notes
├── gallery.ex                       # get_plan_exercise returns tab, diagram, tuning, clips, audio
└── plans.ex                         # stale comment in copy_clips; no logic change
lib/fretmonk_web/
├── components/exercise_components.ex  # material_view/1; clip_row/audio_row `read_only`; template_view uses it
├── components/gallery_components.ex   # exercise_view uses material_view
├── live/exercise_editor_live.ex       # Customize draft carries clips, audio, tuning, tab, diagram
├── controllers/error_json.ex          # 413 body naming the limit
└── (router, endpoint unchanged)
lib/mix/tasks/templates.push.ex, content.push.ex   # accept JSON; print 413 message; exit non-zero
assets/js/material_view.ts             # NEW external hook: renderReadOnly + renderSession
assets/js/app.ts                       # register MaterialView hook
assets/css/app.css                     # read-only row/material card styles from tokens only
priv/content/templates.json            # starter tab + diagram + tuning
priv/gettext/{default.pot,en,pt_BR}    # new keys; assets/js/i18n/locales for the hook line
docs/operations/team-content.md        # "Material" section + full example + 413
docs/system-design/03-domain-components.md  # § 15 read-only row variant
docs/system-design/06-screens.md            # § 8 template view and gallery exercise compositions
test/fretmonk/templates/material_input_test.exs   # NEW
test/fretmonk/templates_test.exs, team_content_test.exs, plans_test.exs, gallery_test.exs
test/fretmonk_web/controllers/team_template_controller_test.exs, team_content_controller_test.exs
test/fretmonk_web/live/…template view, gallery exercise, Customize LiveView tests
test/mix/tasks/templates_push_test.exs, content_push_test.exs   # NEW (Req.Test stub)
assets/test/material_view.test.ts                  # NEW
e2e/tests/templates-material.spec.ts               # NEW; e2e/support/templates.ts gains material fixtures
```

**Structure Decision**: the existing single Phoenix application layout — server contexts in
`lib/fretmonk/`, web layer in `lib/fretmonk_web/`, Mix tasks in `lib/mix/tasks/`, client
hooks in `assets/js/`, ExUnit in `test/`, Vitest in `assets/test/`, Playwright in `e2e/`.
Template-specific validation stays in the `Templates` context (`lib/fretmonk/templates/`),
reusing the `Exercises` schemas rather than moving them. `test/mix/tasks/` is the only new
directory.

## Phase 0 / Phase 1 outputs

- [research.md](research.md) — R-01 gap analysis, R-02 validation reuse, R-03 error contract,
  R-04 storage, R-05 change detection, R-06 Customize, R-07 read-only display, R-08 413,
  R-09 size budget, R-10 starter data, R-11 tests.
- [data-model.md](data-model.md) — no migration; field rules; comparable material; codes.
- [contracts/team-api-material.md](contracts/team-api-material.md),
  [contracts/ui-material-views.md](contracts/ui-material-views.md).
- [quickstart.md](quickstart.md).

## Implementation order (for /speckit-tasks)

1. `MaterialInput` + `Input` wiring (US1 validation) → tests per code/path.
2. `Exercise.template_changeset`, `Templates.replace_material/2`, `Material` + `unchanged?/2` (US1 storage, US2).
3. `TeamContent` parity tests; `ErrorJSON` 413; Mix tasks (US1, US5).
4. Copy and practice coverage; Customize prefill (US3, US4-2).
5. `material_view/1`, `read_only` rows, `MaterialView` hook, both views, CSS, catalogs, design docs (US4).
6. Starter data, team guide, SC-006 size test (US5).
7. Playwright `templates-material.spec.ts`; conformance audit with material; `mix precommit`.

### Pre-merge manual verification (to be copied into tasks.md)

- Compare `/exercises/:id` (template with material) and `/gallery/plans/:key/exercises/:template_key` with `exercise-editor.png` and `06-screens.md` § 8 at 1440 and 320 points wide, in both themes; record the result in the PR.
- Play one real YouTube clip and one real `https` audio item from a template block in practice on a real device and confirm start/stop/loop behave as for an own exercise.

## Complexity Tracking

No constitution violations. Decisions with a rejected simpler-looking alternative:

| Decision | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Separate JSON-shape layer (`MaterialInput`) in front of the reused changesets | The API accepts whole seconds only and must report per-entry paths and API codes | Calling `Exercise.changeset/2` directly accepts `"90"` as a time and yields catalog keys without list paths |
| 413 JSON chosen by `accept` header | `Plug.Parsers` raises before the router, so the error view follows content negotiation | A path-specific content-length plug misses chunked bodies and duplicates the parser limit |
| Read-only variant of existing rows instead of a new list component | FR-009 requires the own-exercise components | A new component would need its own design-system entry and drift from the editor rows |
