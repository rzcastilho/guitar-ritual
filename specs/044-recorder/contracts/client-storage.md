# Contract: client storage of the recorder

| Storage | Name | Scope | Module |
|---|---|---|---|
| IndexedDB | database `fretmonk-recordings` v1, store `recordings` (`keyPath: "id"`), index `by_owner_exercise` on `["owner_id","exercise_id"]` | device; rows scoped by owner and exercise | `assets/js/practice/recorder_store.ts` |
| localStorage | `fretmonk:tuner:explained` = `"1"` (existing, shared with the tuner) | device, not per owner | `assets/js/practice/tuner_explained.ts` (`ExplainedFlag`) |

The record shape and the rules are in [data-model.md](../data-model.md) § 2 and § 4.

## Guarantees

- The recorder never writes to `guitar-ritual` (practice store and outbox). Account deletion's
  `removeOwner` therefore does not touch recordings, which is what the delete-account screen
  promises ("recordings stay on this device").
- Rows are written only by Keep and deleted only by the second press of the armed delete. There is
  no other write path: no auto-keep, no migration, no cleanup job.
- `QuotaExceededError` maps to `no_space`. Any other write failure maps to `save_failed`
  (research R-11).
- No recording, take, count or event reaches the server. That rules out `pushEvent`, the outbox,
  `fetch`, the LiveView socket, measurement events, the data export (035), plan copy (012) and
  publication (037).
- There is no `localStorage` key for recordings and no legacy key to migrate
  (`storage_migration.ts` is not involved).

## Server payload

The server payload is unchanged. The practice `load` reply already gives each block `exercise_id`
and `tools` (with `"recorder"` when it is on), so no server contract changes. The test-support
fixture already accepts `recorder` in a block's tools
(`lib/fretmonk_web/controllers/test_support_controller.ex`).
