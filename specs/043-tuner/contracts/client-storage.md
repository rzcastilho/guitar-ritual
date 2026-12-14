# Contract: client storage — "explanation seen"

| Key | Values | Scope | Module |
|---|---|---|---|
| `fretmonk:tuner:explained` | `"1"` or absent | device (`localStorage`), not per owner, not on the account | `assets/js/practice/tuner_explained.ts` |

```ts
readExplained(storage?: Storage): boolean          // never throws; failure → false
writeExplained(storage?: Storage): void            // never throws; failure is swallowed
```

- Written on the "Allow microphone" press, **before** `getUserMedia` is called (US2-2).
- The engine keeps an in-memory copy, so a failed write still hides the explanation for the rest of
  the engine's life.
- No legacy key exists; no migration (`storage_migration.ts` is not involved).
- Nothing else the tuner produces is stored anywhere (FR-016): no IndexedDB record, no outbox fact,
  no `pushEvent`, no measurement event.
- Data export (`035-export-data`) is unaffected: it exports server data only.
