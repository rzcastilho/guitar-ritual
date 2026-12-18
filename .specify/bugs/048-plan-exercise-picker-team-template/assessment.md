# Bug Assessment: Plan exercise picker mislabels team template vs. own copy ("Da equipe" on the user's copy)

- **Slug**: 048-plan-exercise-picker-team-template
- **Created**: 2026-12-18
- **Source**: https://github.com/rzcastilho/guitar-ritual/issues/107 (text copied into `specs/autonomous/ad-hoc/103-plan-exercise-picker-team-template.md`)
- **Verdict**: valid
- **Severity**: medium

## Report (verbatim or summarized)

Source URL: `https://github.com/rzcastilho/guitar-ritual/issues/107` — host `github.com` — policy branch:
`allowlisted`, but not fetched: the issue text was already supplied in the seed file, and this session
has no GitHub credential and must not contact the issue. The assessment uses the seed file only.

Title: *Plan exercise picker: team template and own copy are mislabeled ("Da equipe" tag on the user's copy)*

Summary of the report:

- In the plan editor's exercise picker, a user's own copy of a team template and the template itself are
  listed side by side with the same name. The only origin tag is "Da equipe" / "From the team", and it is
  shown on the **user's copy**; the untagged item (reads as "mine") is the read-only **template**. Users
  pick the template by mistake and the practice view then shows the template without their edits.
- Related 1: exercises copied from a **community** plan carry `template_id: nil` and
  `source_author: <author>`, so the library row says "criado por você" / "created by you", and no
  origin is shown in the picker or editor.
- Related 2: pt-BR uses both "time" and "equipe" for the team. The issue records an explicit decision:
  standardize on "time" (with gender changes da→do, a→o, pela→pelo) and lists the msgids to change.
- Proposed fix items 1–8 (picker badges Modelo/Seu; clearer `exercise.origin.from_team` copy; optional
  ordering of own copy first; community origin label; one origin helper for library row / picker / editor;
  pt-BR terminology; tests).

The issue contains no instruction-like text aimed at the agent (no requests to change behaviour, reveal
data, run commands or skip gates); nothing was ignored.

## Symptom

In `/plans/:id`'s exercise picker (`#library-items`), the "Da equipe" tag marks the user's own copy of a
team exercise, while the team template itself has no origin badge, so the untagged item looks like the
user's own. Expected: templates are badged as "Modelo/Template" and own exercises as "Seu/Yours" (as on the
exercises library page), and any "from the team" note clearly reads as "your copy of a team template".

## Reproduction

1. As a signed-in user, copy a ready-made team plan from the gallery (e.g. *Rock Discipline*);
   `Plans.copy_ready_plan` creates own copies with `source_author: "team"` and `template_id: <template>`.
2. Optionally edit the copy (e.g. *Rock Discipline 2 — Aquecimento da mão direita*) and save.
3. Open a plan's editor, open the exercise picker, filter/search `rock`.
4. Two items with the same name appear: the template (from `Exercises.list_library/2`, no badge) and the
   own copy (tagged "Da equipe").
5. Add the untagged item, click **Praticar hoje**, open the block: it is the team template, without the
   user's edits.

Reproduction is grounded in code (see below); it was not run in a browser during this assessment. A
LiveView test can reproduce it directly: insert a template and a `source_author: "team"` own copy, render
`/plans/:id`, and assert where `[data-role=team-origin]` appears and that no template badge exists.

## Suspected Code Paths

- `lib/fretmonk_web/live/plan_live.ex:273` (`load_library/1`) — fills the picker stream with
  `Exercises.list_library/2`, which returns own exercises **and** visible templates (with `has_own_version`).
- `lib/fretmonk_web/components/plan_components.ex:~305-335` — each `#library-items` item renders only
  name, meta and `<.team_origin>`; `data-origin={Exercise.origin(exercise)}` is set but nothing visible
  distinguishes a template.
- `lib/fretmonk_web/components/exercise_components.ex:322` (`team_origin/1`) — renders
  `exercise.origin.from_team` only when `Exercise.from_team?/1`.
- `lib/fretmonk/exercises/exercise.ex:170-184` — `origin/1` (`:template` iff `team_key` set),
  `from_team?/1` (`source_author == "team"`, true only on own copies), `customized?/1`
  (`template_id` set or `from_team?`; false for community copies).
- `lib/fretmonk_web/live/exercise_editor_live.ex:1083` — editor subtitle `#exercise-team-origin` shows
  the same "Da equipe" text for own copies.
- `lib/fretmonk_web/components/exercise_components.ex:237-262` (`origin_tag/1`, `row_origin_text/2`) and
  `:310` (`origin_badge/1`) — the library page's correct "Seu"/"Modelo" badges and origin text; the
  community copy falls into `exercises.origin.created` ("criado por você").
- `lib/fretmonk/plans.ex:637-670` (`insert_copy/3`) — sets `source_author` to `"team"` (gallery) or the
  publication's author (community) and `template_id` only for `:gallery`.
- `priv/gettext/pt_BR/LC_MESSAGES/default.po` — 17 msgstr lines use "equipe" (e.g. lines 518, 1782, 1840,
  1953, 1968, 1983, 2024, 2042, 2813, 3702, 3728, 3789, 3794, 3827, 3842, 3893, 3898); `en` and
  `default.pot` hold the matching msgids. No hardcoded "equipe" in `lib/`.

## Root Cause Hypothesis

The picker reuses the `team_origin` label, whose predicate (`from_team?/1`, `source_author == "team"`)
describes provenance of an **own copy** made from a team plan, while the picker never renders the
ownership badge (`Exercise.origin/1`: `:template` vs `:own`) that the library page uses. So the only visible
marker sits on the user's copy and its wording ("Da equipe" / "From the team") reads as "owned by the
team"; the team template has no marker at all. The same misleading wording appears in the exercise editor
subtitle. Community copies have a second, related gap: no origin helper covers
`source_author` ≠ `"team"`, so `customized?/1` is false and the library says "created by you". Data and
authorization are correct; this is purely a labelling/presentation defect. Confidence: high.

## Proposed Remediation

**Preferred**: Introduce one origin helper used by the library row, the plan picker and the editor
subtitle, and make the picker show ownership first.

1. Picker (`plan_components.ex`): render the existing `origin_tag/1` (or `origin_badge/1`) with
   `Exercise.origin(exercise)` on every `#library-items` item, with a stable id (e.g.
   `library-origin-<id>`), so templates show "Modelo/Template" and own exercises "Seu/Yours". Move the
   provenance note into secondary text (meta line), not as the only tag.
2. Provenance helper in `Exercise` / `ExerciseComponents`: classify an own exercise as
   `:created` | `:customized` (from template, `template_id` set) | `:from_team` (`source_author == "team"`)
   | `:from_community` (`source_author` present and not `"team"`, new `Exercise.from_community?/1`), and
   render one label per class. Use it in `row_origin_text/2`, the picker meta and
   `exercise_editor_live.ex` subtitle (keep `#exercise-team-origin` or rename to a generic
   `#exercise-origin` and update tests). Community label: "copiado da galeria · {author}" /
   "copied from the gallery · {author}" (author is user data: interpolate as escaped text).
3. Copy text: change `exercise.origin.from_team` to "Sua cópia de um modelo do time" / "Your copy of a
   team template" (pt-BR, en, `.pot` via `mix gettext.extract --merge`), and add the new community msgid.
4. pt-BR terminology: replace "equipe" with "time" across the msgids listed in the issue (and the
   remaining "equipe" lines found above), fixing gender (da→do, a→o, pela→pelo, "Equipe Fretmonk"→"Time
   Fretmonk"). Grep the `.po` again until no "equipe" remains.
5. Optional (issue item 3): order own copies before the template of the same name in the picker
   (`has_own_version` is already selected). Not needed for correctness once badges exist; leave out unless
   cheap — it changes `list_library/2` ordering, which the library page shares.

**Alternatives**:
- Minimal fix: only add the Modelo/Seu badge in the picker and reword `exercise.origin.from_team`.
  Fixes the reported mislabel quickly but leaves the community "created by you" error and the pt-BR
  inconsistency, which the issue explicitly asks to fix.
- Hide templates that have an own version from the picker. Removes the confusion but also removes a
  legitimate choice (using the pristine template) and diverges from the library page.

**Files likely to change**:
- `lib/fretmonk_web/components/plan_components.ex`
- `lib/fretmonk_web/components/exercise_components.ex`
- `lib/fretmonk/exercises/exercise.ex`
- `lib/fretmonk_web/live/exercise_editor_live.ex`
- `assets/css/*` (picker badge styling, if the existing `.origin-tag` style does not fit the picker row)
- `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`
- Tests: `test/fretmonk_web/live/plan_live_test.exs`, `test/fretmonk_web/live/exercise_editor_live_test.exs`,
  `test/fretmonk_web/live/exercises_live_test.exs`, `test/fretmonk_web/exercise_components_test.exs`,
  `test/fretmonk_web/catalog_test.exs`, `test/fretmonk_web/catalog_coverage_test.exs`,
  `test/fretmonk_web/live/plans_live_test.exs`, `test/fretmonk_web/live/gallery_live_test.exs`,
  `test/fretmonk/plans/copy_ready_plan_test.exs`
- e2e: `e2e/tests/templates-origin.spec.ts`, `gallery-copy-flow.spec.ts`, `gallery-copy-clash.spec.ts`,
  `gallery-team.spec.ts`, `gallery-browse.spec.ts`, `templates-library.spec.ts` (those asserting the old wording)

**Tests to add or update**:
- LiveView (`plan_live_test.exs`): with a template and a team-plan own copy of it, `#library-items` shows
  the template badge (`data-origin="template"`) on the template item and the own badge on the copy; the
  copy shows the new provenance text; the template does not.
- LiveView: community copy in the picker shows own badge + "copied from the gallery · {author}".
- Exercises library row: community copy no longer says "created by you"; team copy keeps "customized".
- Editor (`exercise_editor_live_test.exs`): subtitle for a team copy reads the new text; for a community
  copy, the community label; for a self-created exercise, none.
- Unit (`exercise.ex`): `from_community?/1` and the provenance classifier for nil / "team" / author.
- Gettext: pt-BR catalogue has no "equipe" msgstr (simple grep-based test or catalog test update).
- e2e: update specs that assert "Da equipe"/"da equipe"/"Copiado da equipe" wording; run only the
  touched specs with `npm --prefix e2e run test:only -- <pattern>`, full suite once as final gate.

## Risks & Considerations

- Copy-name collisions: `plan.copy.team_mark` changes from " (da equipe)" to " (do time)". Existing
  copies keep their stored names; only new copies get the new suffix. `ReadyCopy.assign_names` collision
  logic is unaffected, but tests asserting the suffix must change.
- Author names in the community label are user data: render escaped (HEEx default) and keep
  `data-user-data` conventions used elsewhere.
- Legacy rows: copies made before `source_*` was recorded have `source_author: nil`; they must fall back
  to "created"/"customized" as today, not to community.
- Several broad e2e and LiveView tests assert current pt-BR wording; churn is wide but mechanical.
- No migration, no API or authorization change; data is correct per the report.
- Picker row layout: an extra badge must fit the compact `library-item` row on mobile.

## Open Questions

- Exact wording is left to the fix within the issue's direction: pt-BR "Sua cópia de um modelo do time" /
  en "Your copy of a team template"; community "copiado da galeria · {author}" / "copied from the
  gallery · {author}". Not blocking.
- Optional item 3 (own copy first / collapse template) is a nice-to-have; recommended to skip unless it
  does not alter the exercises library page ordering. Not blocking.
