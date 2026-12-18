# Bug Verification: Plan exercise picker mislabels team template vs. own copy

- **Slug**: 048-plan-exercise-picker-team-template
- **Tested**: 2026-12-18
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Summary

The reported mislabel no longer reproduces: in the plan picker the team template carries the `template` tag and no provenance note, and the user's copy carries the `own` tag plus the "your copy of a team template" note. Community copies are no longer "created by you", and the pt-BR catalogue has no "equipe". The full ExUnit suite (2494 tests) and the touched Playwright specs pass, with no regressions attributable to the fix.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Reproduction (post-fix) | LiveView reproduction of the assessment scenario (template plus `source_author: "team"` own copy, render `/plans/:id`): `mix test test/fretmonk_web/live/plan_live_test.exs` (test "a team template and the user's copy of it are told apart in the picker", plus community-copy test) | pass | Template item has `#library-origin-<id>[data-origin='template']` and no note; copy has `[data-origin='own']` plus the `team_copy` note. Not exercised by hand in a browser; the browser specs below cover the library and gallery-copy flows but do not assert picker tags. |
| New / updated tests | `mix test test/fretmonk/exercises/exercise_test.exs test/fretmonk_web/live/plan_live_test.exs test/fretmonk_web/live/exercise_editor_live_test.exs test/fretmonk_web/exercise_components_test.exs test/fretmonk_web/catalog_test.exs` | pass | 465 passed, 1 skipped, 0 failed. |
| Regression suite | `mix test` (full ExUnit); `npm --prefix e2e run test:only -- templates-origin gallery-copy-flow templates-library gallery-copy-clash plan-library` | pass | ExUnit: 2494 passed, 1 skipped. Playwright: 14 passed. Second e2e batch (`templates-plan plan-a11y audit-045-layout audit-label-inset gallery-team gallery-browse`): 110 passed, then 2 failures in `gallery-browse`/`gallery-team` when run beside other specs on 4 workers. Re-run alone (`gallery-team gallery-browse`, 1 worker): 6/6 passed. Those specs mutate shared gallery state, so the failure is parallel interference, not the fix. Full Playwright suite not run (about 20 min, final pipeline gate). |
| Lint / type-check | `mix format --check-formatted`; `mix compile --warnings-as-errors --force`; `MIX_ENV=test mix gettext.extract --check-up-to-date`; `grep -ci equipe priv/gettext/pt_BR/LC_MESSAGES/default.po` | pass | All clean; "equipe" count in pt-BR `.po` is 0. JS typecheck not run (no TS changed). |

## Output Excerpts

```
Result: 465 passed, 1 skipped            (targeted ExUnit)
Result: 2494 passed (1 doctest, 2493 tests), 1 skipped   (full ExUnit)
14 passed (1.2m)                         (e2e: origin/library/gallery-copy)
6 passed (44.8s)                         (e2e: gallery-team gallery-browse, 1 worker)
```

## Residual Risks

- Picker tag and note were verified in LiveView tests, not visually in a browser; mobile fit of the extra tag is covered only indirectly by the passing layout, a11y and label-inset audits.
- The full Playwright suite was not run here; `gallery-browse`/`gallery-team` are sensitive to parallel workers when selected together with other specs.
- Existing copies keep their old stored names (" (da equipe)"); only new copies get " (do time)".
- Optional item 5 (own copy ordered before the template) was intentionally skipped, so same-name items remain adjacent, now distinguished by tags.

## Recommendation

Close the bug: the symptom no longer reproduces and the full ExUnit suite, lint and the touched e2e specs pass. Run the full Playwright suite once as the pipeline's final gate.
