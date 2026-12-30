# Contract: service worker and offline app shell

Extends the 064 worker (`assets/js/sw.ts`, `specs/064-installable-app/research.md` R-13). Research
R-03, R-04, R-09.

## Cache

- Name `fm-offline-v3` (older `fm-offline-*` caches deleted on activate, as delivered).
- Contents: `/offline` (the app shell document) and every `/assets/...` URL it links (`app.css`,
  `app.js`) or lists in `body[data-precache]` (AudioWorklet modules, samples, fonts). Nothing with
  account data is ever cached.
- Refresh: on message `{type: "refresh-shell"}` (posted by `app.ts` on each connected page load) or
  `{type: "language-changed"}`, the worker fills a new cache `fm-offline-v3-<n>` and replaces the old
  one only when every file was fetched; a partial refresh leaves the previous cache.

## Navigation routing

| Navigation | Network outcome | Answer |
|---|---|---|
| any, while `device.sign_out_owed` exists | `POST /sign-out/device` → `204` | delete marker, then the network answer of the navigation. |
| any, while `device.sign_out_owed` exists | network error | cached shell. |
| `/practice` (path exactly, any query) | answer within 5 000 ms | network answer. |
| `/practice` | error or no answer in 5 000 ms | cached shell (late answer discarded). |
| every other path (including `/`) | answer | network answer. |
| every other path | error | cached shell. |
| non-navigation requests | — | not intercepted, except GETs of URLs in the cache, served cache-first. |

No `clients.claim()`; a new worker controls pages from the next full load (064 FR-013/FR-014).

## Shell boot decision (`assets/js/offline_shell.ts`, run by `app.ts` when `body[data-offline-shell]`)

| Condition | Result |
|---|---|
| path `/practice`, usable kept week (data-model § 1) has today, `status ok` | mount the practice engine on the kept-week host; show `#practice-plan-from`. |
| path `/practice`, usable kept week has today, `status empty` | the same "nothing planned today" state as online. |
| path not `/practice`, usable kept week has today | `#offline-notice` + `#offline-notice-back-to-practice` (link to `/practice`). |
| no usable kept week, or today outside it, or owed sign-out | `#offline-notice` as delivered, no link. |

## Tests

- Vitest: routing table above as a pure function (`swRoute(request, state)`), boot decision table.
- Playwright: `practice-offline-start.spec.ts` (offline and 5 s delay), `offline-notice-back-to-practice.spec.ts`.
