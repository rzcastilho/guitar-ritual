# Data Model: Light theme and theme preference

**Feature**: `011-theme-preference` | **Date**: 2026-12-08 | Decisions: [research.md](./research.md)

## 1. Theme preference (persisted) — `users.theme`

An account-level setting; belongs to exactly one user (the row it lives on). No history.

| Attribute | Database | Ecto (`GuitarRitual.Accounts.User`) | Rule |
|---|---|---|---|
| `theme` | `text NOT NULL DEFAULT 'system'` | `field :theme, Ecto.Enum, values: [:system, :dark, :light], default: :system` | One of `system`, `dark`, `light` |

**Constraints**

- Check constraint `users_theme_allowed`: `theme IN ('system', 'dark', 'light')`.
- Migration `add_theme_to_users` (generated with `mix ecto.gen.migration add_theme_to_users`):
  adds the column with the default, so every existing account reads `system` (FR-002, US1-3).
  Reversible (`remove :theme`).

**Changesets**

- `User.theme_changeset(user, %{theme: value})`: casts only `:theme`, `validate_required`,
  `validate_inclusion(:theme, [:system, :dark, :light])`, `check_constraint(:theme, name: :users_theme_allowed)`.
- `User.identity_changeset/2` is unchanged and never casts `:theme`. The sign-in upsert's
  `on_conflict` replace list (`name, email, photo_url, last_access_at, updated_at`) does not include
  `theme`, so re-signing in keeps the stored choice.

**Context API** (`GuitarRitual.Accounts`)

| Function | Contract |
|---|---|
| `theme(%User{})` | Returns `:system`, `:dark` or `:light`; `nil`/unknown → `:system` (FR-018). |
| `update_theme(%Scope{user: user}, value)` | `value` is one of the strings `"system" | "dark" | "light"` (or the matching atoms). Updates **only** `scope.user`'s row (FR-016; the user is never taken from input). Returns `{:ok, %User{}}`, `{:error, :invalid}` for any other value (no write), or `{:error, :db_error}` on `DBConnection.ConnectionError`/`Postgrex.Error` (including the injected `:theme_save` fault). Idempotent: writing the current value succeeds. |
| `parse_theme(term)` | `"system" | "dark" | "light"` → `{:ok, atom}`; anything else → `:error`. Never calls `String.to_atom/1`. |

**State transitions**: any value → any value, by the owner only. No terminal state.

```text
        update_theme            update_theme
system ───────────────▶ dark ───────────────▶ light
   ▲                                             │
   └─────────────────────────────────────────────┘   (all six transitions allowed; same→same is a no-op write)
```

## 2. Applied theme (derived, never stored)

The theme actually painted: `dark` or `light`. Computed by the browser from the `<html>` attributes
the server renders and, for "follow the system", from the device's `prefers-color-scheme`.

| Preference source | Rendered `data-theme` | Applied theme |
|---|---|---|
| Signed-in, `dark` | `dark` | dark |
| Signed-in, `light` | `light` | light |
| Signed-in, `system` / missing | *(absent)* | light if the system asks for light, else dark |
| Signed-out page, 404, 500, offline | *(absent)* | light if the system asks for light, else dark |
| Visit override present and valid (§ 3) | override's value (`dark`/`light`/absent for `system`) | as above |

The full attribute contract is in [contracts/theme-application.md](./contracts/theme-application.md).

## 3. Visit override (transient, client-written cookie)

Carries an **unsaved** choice across a full-document in-app navigation (research R-06).

| Attribute | Value |
|---|---|
| Name | `_gr_theme_visit` |
| Value | `<user_id>.<theme>` where `theme ∈ {system, dark, light}` |
| Attributes | `Path=/; Max-Age=10; SameSite=Lax` (+ `Secure` on HTTPS) |
| Written by | `assets/js/theme.ts`, only while the selection is unsaved, on a same-origin link click |
| Read by | the root layout's theme attributes on a full load |
| Accepted when | a user is signed in, `user_id` equals `current_scope.user.id`, and `theme` parses |
| Lifetime | deleted by the server response that consumed it; cleared by the client after a live navigation completes or a save succeeds; expires after 10 s otherwise |

**Validation**: anything malformed, for another user, or on a signed-out page is ignored (and
deleted). It never changes stored data.

## 4. Client selection state (in memory, `ThemeControl` hook)

| Field | Meaning |
|---|---|
| `selected` | `system | dark | light`; mirrors `<html data-theme-preference>` |
| `seq` | number of the latest `theme:set` sent; replies with a lower `seq` are ignored |
| `save` | `idle → saving → saved → idle` (3 s) or `saving → not_saved`; `not_saved → saving` on "Try again" or a new choice |
| `unsaved` | true from a failed save (or `data-theme-unsaved` on load) until a successful save |

```text
            choose / retry                reply ok (latest seq)          3 s
  idle ───────────────────▶ saving ─────────────────────────▶ saved ─────────▶ idle
                              │  reply !ok │ not connected │ 5 s timeout
                              ▼
                          not_saved ──── choose / Try again ───▶ saving
```

## 5. Catalog entries (new)

| Where | Key | EN | PT-BR |
|---|---|---|---|
| Gettext `default` | `account.theme.label` | Theme | Tema |
| Gettext `default` | `account.theme.option.system` | System | Sistema |
| Gettext `default` | `account.theme.option.dark` | Dark | Escuro |
| Gettext `default` | `account.theme.option.light` | Light | Claro |
| Client catalog | `theme.announce.dark` | Theme: dark | Tema: escuro |
| Client catalog | `theme.announce.light` | Theme: light | Tema: claro |
| Client catalog | `theme.announce.system` | Theme: follows the system | Tema: segue o sistema |
| Client catalog | `state.saving` | Saving… | Salvando… |
| Client catalog | `state.saved` | Saved | Salvo |
| Client catalog | `state.not_saved` | Not saved. Your changes are still on screen. | Não salvo. Suas alterações continuam na tela. |
| Client catalog | `common.retry` | Try again | Tentar de novo |

State and retry values are copied from `docs/system-design/strings.*.json` (`state.saving`,
`state.saved`, `state.notSaved`, `common.retry`). If a key with the same value already exists in the
client catalog, it is reused instead of duplicated.
