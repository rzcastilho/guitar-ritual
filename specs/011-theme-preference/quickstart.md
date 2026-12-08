# Quickstart: Light theme and theme preference

**Feature**: `011-theme-preference` | **Plan**: [plan.md](./plan.md) | Contracts:
[theme-application](./contracts/theme-application.md), [ui-theme-control](./contracts/ui-theme-control.md),
[live-events](./contracts/live-events.md) | Data: [data-model.md](./data-model.md)

This is a validation guide: how to prove the feature works end to end. It contains no
implementation.

## Prerequisites

```bash
mise install                    # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 (mise.toml)
docker compose up -d --wait db  # PostgreSQL 18 on localhost:5432; returns once pg_isready passes
mix setup                       # deps, ecto.create + migrate (adds users.theme), assets
npm --prefix assets ci && npm --prefix e2e ci   # @playwright/test pinned to 1.65.2
```

Database check (one new column, default and constraint):

```bash
docker compose exec db psql -U postgres guitar_ritual_dev -c '\d users'
# expect: theme | text | not null default 'system'::text
#         Check constraints: "users_theme_allowed" CHECK (theme = ANY (ARRAY['system','dark','light']))
docker compose exec db psql -U postgres guitar_ritual_dev -c "select theme, count(*) from users group by theme"
# expect: every pre-existing account reads 'system'
```

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: exit code 0.

## 2. Server checks (ExUnit)

```bash
mix test test/guitar_ritual/accounts/theme_test.exs           # changeset + constraint; default system; update_theme owner-only; invalid → no write; db error → {:error, :db_error}; sign-in upsert keeps theme
mix test test/guitar_ritual_web/theme_attrs_test.exs          # <html> attributes for dark/light/system/signed-out; terms & privacy signed-in use preference; visit cookie accepted only for same user + valid value, then deleted
mix test test/guitar_ritual_web/design_tokens_test.exs        # updated: no data-theme on root (signed out), 404, 500, offline; offline inline dark AND light values == tokens.css; media-scope.css == dark values
mix test test/guitar_ritual_web/stylesheet_tokens_test.exs    # updated: only the switching rule mentions data-theme in app.css; no color literals outside tokens.css / media-scope.css
mix test test/guitar_ritual_web/live/account_menu_test.exs    # control ids, group label, one aria-pressed, order before #sign-out; render_hook "theme:set" ok / invalid / injected failure replies
mix test test/guitar_ritual_web/catalog_test.exs test/guitar_ritual_web/catalog_coverage_test.exs   # new keys in pt-BR and en; EN option labels not longer than PT
MIX_ENV=test mix gettext.extract --check-up-to-date
```

Expected: all pass.

## 3. Client checks (Vitest)

```bash
npm --prefix assets test -- theme.test.ts
```

Expected: apply/remove `data-theme` synchronously inside a `data-theme-switching` window; announcement
text per value; "Saving…" only after 300 ms; "Saved" cleared after 3 s; `ok:false`, not-connected and
5 s timeout → "Not saved" with Try again; out-of-order replies → latest `seq` wins; Try again sends the
currently selected value; visit cookie written on link click only while unsaved, cleared after a
successful save and after `phx:page-loading-stop`.

## 4. Browser checks (Playwright, `MIX_ENV=e2e`)

```bash
npm --prefix e2e test -- tests/theme-preference.spec.ts   # all user stories below
npm --prefix e2e test -- tests/theme.spec.ts              # updated: dark values with data-theme=dark; light values (page #f4f4f8, surface #ffffff, raised #ececf2) with light
npm --prefix e2e test -- tests/a11y.spec.ts               # updated: axe zero violations (incl. color-contrast) on every screen in BOTH themes at 1440 and 320, account panel open
npm --prefix e2e test -- tests/layout.spec.ts             # updated: element boxes identical dark vs light at 320 and 1440 (SC-001)
npm --prefix e2e test -- tests/account-menu.spec.ts tests/keyboard.spec.ts   # updated: Tab order trigger → System → Dark → Light → (Try again) → Sign out; Enter/Space select
npm --prefix e2e test -- tests/offline.spec.ts tests/not-found.spec.ts       # updated: offline and 404 follow the emulated color scheme
npm --prefix e2e test                                      # whole suite: 001–010 specs still pass
```

Scenarios covered by `theme-preference.spec.ts` (each is one test):

| Scenario | Setup | Expected |
|---|---|---|
| US1-1/3 | New user, `colorScheme: light` | Every frame screen has light page color; `System` pressed |
| US1-2 | Same, then `emulateMedia({colorScheme: 'dark'})` and back | Switches both ways, no navigation, `getAnimations()` empty |
| US2-1 | Open panel at 320, PT | Label + three items on one row, none truncated, one pressed, ≥ 44 high |
| US2-2 | System light, press Dark | Dark in the same frame; `#theme-announcement` = "Tema: escuro"; "Salvo" shown then gone after 3 s |
| US2-3 / SC-005 | Press Dark, new browser context signs in as same user (light scheme) | Dark on first page |
| US2-4 | Press Light with scheme dark, then flip scheme | Stays light |
| US3-1 / SC-004 | Preference opposite to scheme; `app.js` held back by route interception; 10 loads + Plan ↔ Practice navigations | Computed page background at first paint always the preferred theme |
| US3-2 | Signed out, both schemes | Sign-in, terms, privacy, 404, 500 (test route) follow scheme |
| US3-3 | Signed in Light, scheme dark | Terms and privacy light |
| US3-4 | Offline fallback via service worker, both schemes | Follows scheme |
| US4-1 | `POST /__test__/account/fail-next-theme-save`, press Light | Light applied; "Não salvo…" in `role=alert`; `#theme-save-retry` visible |
| US4-2 | Then Try again | "Salvo", stored value is light (new context sees light) |
| US4-3 | Fail save, navigate Practice → Exercises → Plan → Practice; then reload | Light throughout navigation; reload renders stored preference |
| Offline choice | `context.setOffline(true)`, press Dark | Dark applied, "Não salvo…" shown |
| Rapid changes | Press Dark, Light, System quickly | System pressed and stored |
| US5-1/2 | Light theme, all screens | Operable controls bordered with `border.control`; axe contrast clean |
| US5-3 | Practice with clip, both themes | Player area background `#0c0d12` |

Expected: all pass.

## 5. Pre-merge manual verification (operator, not a task)

Per constitution v1.3.0 these go under `### Pre-merge manual verification` in `tasks.md` and are
recorded in the PR description:

- First visual review of every real screen in the light theme (the design has no drawn light screen;
  clarification: the PR review is this review), noting any surface that looks wrong.
- Placement of the control in the account menu confirmed at PR review.
- On a real phone and desktop, toggle the OS appearance with "System" selected and confirm the
  product follows without reload.
