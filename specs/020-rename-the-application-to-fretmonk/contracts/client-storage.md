# Contract: Client storage migration

**Module**: `assets/js/storage_migration.ts` (new) | **Requirement**: FR-013 | **Data model**: [data-model.md § 3](../data-model.md)

## 1. `migrateKey`

```ts
type MigratableStorage = Pick<Storage, "getItem" | "setItem" | "removeItem">

/** Reads `newKey`, moving a value found only under `oldKey` to `newKey` first. */
export function migrateKey(storage: MigratableStorage | undefined, oldKey: string, newKey: string): string | null
```

| Precondition | Postcondition | Returns |
|---|---|---|
| `storage` is `undefined` | — | `null` |
| new absent, old absent | unchanged | `null` |
| new present | old removed if present | new value |
| new absent, old present | new = old value, then old removed | old value |
| any storage call throws | no further calls | `null` if nothing was read, otherwise the value read |

Never throws. Calling it twice yields the same storage state and the same return value.

## 2. Call sites

| Caller | Old key | New key |
|---|---|---|
| `session_owner.ts` `storedOwnerId(storage)` | `guitar-ritual-owner` | `fretmonk-owner` |
| `practice/mute_preference.ts` `readMuteVideo(ownerId, storage)` | `guitar-ritual:metronome:mute-video:${ownerId ?? "anonymous"}` | `fretmonk:metronome:mute-video:${ownerId ?? "anonymous"}` |

- Writers (`initSessionOwner`, `writeMuteVideo`) write only the new key.
- `session_owner.ts` `StorageLike` gains `removeItem`; existing tests' fakes add it.
- The old key strings live only in these two modules, each next to a comment: "pre-Fretmonk key, migrated on read (feature 020)". They are allowed SC-001 exceptions only as part of the migration code; see [rename-map.md § 4](./rename-map.md).

## 3. Kept and renamed identifiers

- `practice/store.ts`: `DB_NAME = "guitar-ritual"` kept, with the comment: kept so queued facts and day states written before the Fretmonk rename stay readable; moving them would risk losing or duplicating facts (constitution Principle I).
- `sign_in.ts`: `CHANNEL_NAME = "fretmonk-auth"`, `POPUP_NAME = "fretmonk-google"`.
- `practice/outbox.ts`: `LOCK_NAME = "fretmonk-outbox"`.
- `theme.ts` and `FretmonkWeb.UserAuth`: visit cookie `_fm_theme_visit` (server and client MUST agree; a unit test on each side asserts the literal).
- `sw.ts`: `CACHE_PREFIX = "fm-offline-"`; activate deletes every cache whose name is not `CACHE_NAME`.

## 4. Required client tests (Vitest)

- `assets/test/storage_migration.test.ts`: neither, new-only, old-only, both, second call idempotent, throwing `getItem`, throwing `setItem` (old key MUST remain), `undefined` storage.
- `session_owner.test.ts`: an old-only device returns the old owner and ends with only `fretmonk-owner`.
- `practice_mute.test.ts`: old-only per-owner key is read as on and moved; another owner's old key is untouched.
- `sw.test.ts`: with caches `gr-offline-v1` and `fm-offline-v1`, `activate` leaves only `fm-offline-v1`.
- `practice_outbox.test.ts` / store tests: `DB_NAME === "guitar-ritual"` (guards the keeper).
