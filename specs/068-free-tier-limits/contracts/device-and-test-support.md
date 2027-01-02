# Contract: device limits and test support

## Server → device: kept takes (FR-002, FR-015, FR-017)

The practice session's `PracticeEngine` hook element gains one attribute, same convention as
`data-max-tablatures` (057 `client-entitlements.md`):

| Attribute | Value | Source |
|---|---|---|
| `data-max-kept-takes` | decimal integer ≥ 1, **omitted** when `:unlimited` | `Entitlements.limit(scope, :kept_takes_per_exercise)` at mount |

Device behavior (`assets/js/practice/recorder.ts`, `recorder_store.ts`, `kept_week.ts`):

- Parsed once at mount into the recorder state (`maxKeptTakes: number`, `Infinity` when absent or
  invalid: the device never refuses sooner than the server).
- Before `start()`: `kept = await store.list(ownerId, exerciseId)`; if `kept.length >= maxKeptTakes`,
  the recording does not start, the microphone is not opened, and the notice
  `recorder.limit.kept_takes` (plural `{count}` = max) is shown with focus, listing the kept takes
  with their existing play and delete controls; after a delete, Record works.
- A take in progress always finishes and is kept (`keep()` unchanged); the limit is not re-read
  during a session.
- The kept week (065) stores `maxKeptTakes` with the week; an offline start uses it; the next online
  mount replaces it (corrects at next contact).
- Takes on other devices are neither counted nor touched.
- No constant for this value in `assets/js` (single-source test scans `assets/js/practice/`).

Device → server: nothing new. The device never sends a tier or a limit.

## Test support (test environment only)

Under the existing `/__test__` scope (`router.ex`, `TestSupportController`, mounted only when the
test-support routes are enabled; never in production):

| Request | Effect |
|---|---|
| `POST /__test__/tier` `{"tier": "free" \| "pro"}` | sets `users.tier` of the signed-in test user (test-only exception to "never written", FR-023 covers product code) |
| `POST /__test__/seed/exercises` `{"count": n, "touch_order": "asc"}` | creates n own exercises with strictly increasing `updated_at` |
| `POST /__test__/seed/plans` `{"count": n, "active": k}` | creates n plans, k stored-active (bypasses the tier limit to model a Pro account) |
| `POST /__test__/seed/clips` `{"exercise_id", "count": n, "tablatures": m}` | sets n clips and m tablatures on an exercise, bypassing the limit |
| `POST /__test__/seed/history` `{"weeks": n}` | logs practice in each of the last n weeks |

Existing seeders that read Entitlements (`test_support_controller.ex:781, :820, :960`) keep reading
them. Recorder takes are seeded in the browser through the existing IndexedDB test seam.
