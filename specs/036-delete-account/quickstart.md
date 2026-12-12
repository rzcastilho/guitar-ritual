# Quickstart: validating "Delete my account"

**Feature**: 036-delete-account | **Plan**: [plan.md](plan.md) | Contracts:
[http-delete](contracts/http-delete.md), [ui-delete-screen](contracts/ui-delete-screen.md) |
Data: [data-model.md](data-model.md)

## Prerequisites

```bash
mise install                         # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0
docker compose up -d --wait db       # PostgreSQL 18 on localhost:5432, healthy (pg_isready)
mix deps.get && mix ecto.setup       # no new migration in this feature
(cd assets && npm ci) && (cd e2e && npm ci)
```

## 1. Automated checks

```bash
mix test test/fretmonk/accounts/delete_account_test.exs                  # erasure set, anonymized events, other user + Team unchanged, rollback, not_found, late fact
mix test test/fretmonk/metrics/anonymization_test.exs                    # 029 trigger still holds
mix test test/fretmonk_web/controllers/account_delete_controller_test.exs   # 200 + flash + cleared session, 401, 403, 422 (wrong / other-language word), 503, ignored user_id
mix test test/fretmonk_web/live/account_delete_live_test.exs             # screen ids, gate, both languages, menu order
mix test test/fretmonk_web/controllers/page_controller_test.exs          # notice once, in the deletion language
mix test test/fretmonk_web/screen_registry_test.exs                      # /account/delete has a registry row
(cd assets && npm test -- account_delete practice_outbox)                # matching, state machine, outcomes, device discard
(cd e2e && npx playwright test tests/account-delete.spec.ts)             # US1–US4, two tabs, offline, re-sign-in, 320/1440
(cd e2e && npx playwright test tests/a11y.spec.ts tests/gallery-conformance-audit.spec.ts)   # runtime audit over VISITS in e2e/support/conformance.ts
mix precommit                                                            # compile --warnings-as-errors, gettext, format, whole suite
```

Expected: everything passes. The e2e suite runs against the production build with the
simulated Google provider and the `/__test__` seams.

## 2. Manual walkthrough (dev server)

```bash
iex -S mix phx.server    # http://localhost:4000, sign in through the simulated Google screen
```

Seed some data first: create an exercise with a clip, copy a gallery plan, practice a block
and log a tempo.

| # | Step | Expected |
|---|---|---|
| 1 | Open the account menu | "Delete account" sits between "Export my data" and "Sign out", as a neutral outline button (FR-001). |
| 2 | Choose it | `/account/delete`: back link above the one `h1`, the six erased items, the "cannot be undone" sentence, the export suggestion with a link, the recordings notice, the labelled field, Cancel, and a disabled, non-danger Delete (FR-002–FR-005). |
| 3 | Type `delete ` (lower case, trailing space) in English | The button arms (danger outline) and "Ready to delete" is announced (FR-005). |
| 4 | Clear it, then type `EXCLUIR` in English | Not armed. Only the current language's word matches. |
| 5 | Click Cancel (or the back link) | The Plan screen, with all data and the session intact (FR-006). |
| 6 | `curl -i -X POST -b <cookie> -H "x-csrf-token: <token>" -d confirmation=nope http://localhost:4000/account/delete` | `422`, and nothing erased (FR-005, SC-005). |
| 7 | DevTools → Network → Offline on the screen | Delete disabled, and the neutral "you are offline" notice. Back online → previous state (FR-012). |
| 8 | Force a failure: `POST /__test__/account/fail-next-delete` (test/e2e builds), then delete | Error notice with "Try again", no error code. Still signed in, all data present. Retry → success (FR-012, US4). |
| 9 | Delete with the correct word | Lands on `/sign-in` with "Your account was deleted." in the deletion language. A reload shows no notice (FR-008). |
| 10 | Before step 9, open a second tab and a second browser signed in as the same account | The second browser goes to sign-in at once (socket disconnect). The second tab of the same browser goes to sign-in on its next action. No error page (FR-008, FR-016). |
| 11 | Sign in again with the same simulated identity | New empty account: no exercises, plans, history or publications, default preferences, and the first-sign-in welcome (FR-009). |
| 12 | Practise offline as user A with a pending fact, go online only on the delete page, and delete | The `guitar-ritual` IndexedDB holds no record with A's `owner_id`. Recordings are still listed in DevTools (FR-017, FR-004). |

Database checks (replace `<id>` with the deleted user's id):

```bash
docker compose exec db psql -U postgres -d fretmonk_dev -c "
  select (select count(*) from users where id = '<id>') as users,
         (select count(*) from user_sessions where user_id = '<id>') as sessions,
         (select count(*) from exercises where user_id = '<id>') as exercises,
         (select count(*) from plans where user_id = '<id>') as plans,
         (select count(*) from practice_tempo_entries where user_id = '<id>') as tempo,
         (select count(*) from practice_sessions where user_id = '<id>') as practice,
         (select count(*) from usage_events where account_id = '<id>') as events_with_old_id"
# expected: every column 0 (FR-007, SC-002)
docker compose exec db psql -U postgres -d fretmonk_dev -c "select count(*) from gallery_plans"
# identical before and after (FR-010)
```

## 3. Pre-merge manual verification (operator)

- Compare `/account/delete` at 1440 and 320 points, in both themes and both languages, with the
  composition recorded in `docs/system-design/06-screens.md` § 8 (idle, armed, busy, failed,
  offline). Record the result in the registry row's status.
- Using a real screen reader, confirm that the armed, busy, failed and "account deleted"
  announcements are spoken, with the notice in the deletion language.
