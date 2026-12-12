# Data Model: English Interface (034)

Entities from the spec's Key Entities, mapped onto existing tables. One migration
(`mix ecto.gen.migration localize_team_content`) adds columns to two existing text tables;
the account language uses the existing `users.locale` column.

## 1. Supported language (configuration, not a table)

`config :fretmonk, :languages` (list, order matters) and `config :fretmonk,
:default_language`. Read through `Fretmonk.Languages`.

| Field | Type | Rule |
|---|---|---|
| `code` | string, BCP 47 | Unique. Value of `users.locale`, `<html lang>`, client catalog file name, `Intl` locale. |
| `gettext` | string | Directory under `priv/gettext/`. |
| `content` | string | Value of `language` in `exercise_template_texts` / `gallery_plan_texts`. |
| `native_name` | string | Label in the account menu, in its own language ("Português", "English"). Not translated. |

- The **first** entry (`pt-BR`) is the source language and the runtime fallback for
  missing strings and untranslated team content.
- `default_language` (`en-US`) is used when the browser lists no supported language.
- The pseudo-language `qps-ploc` is **not** in this list; it exists only in builds with test
  routes (research R-10).

`Fretmonk.Languages` API: `all/0`, `codes/0`, `supported?/1`, `fetch!/1`,
`source/0`, `default/0`, `gettext_locale/1`, `content/1`, `from_accept_language/1`.

## 2. Account language preference — `users.locale` (existing column)

| Column | Type | Change |
|---|---|---|
| `locale` | `varchar(10) NOT NULL DEFAULT 'pt-BR'` | No schema change. |

- `User.identity_changeset/2`: `locale` is **set by the context, not cast** from identity
  params (programmatic field, AGENTS.md Ecto rule). On insert it is the detected language;
  validation becomes `validate_inclusion(:locale, Languages.codes())`.
- New `User.locale_changeset/2`: casts `locale`, validates inclusion in `Languages.codes()`.
- Upsert on sign-in does **not** replace `locale` on conflict → existing accounts keep
  `pt-BR`.
- No DB check constraint: the allowed set is configuration (a third language must not need
  a migration); the changeset is the only writer.

**States/transitions:** `pt-BR ⇄ en-US` via `Accounts.update_locale/2`, any supported code
to any other. Always set (NOT NULL).

`Accounts.update_locale(%Scope{}, value)` → `{:ok, user}` | `{:error, :invalid}` |
`{:error, :db_error}`; same fault-injection seam as `update_theme/2`
(`maybe_fail!(:locale_save, …)`).

## 3. Session keys

| Key | Value | Writer | Reader |
|---|---|---|---|
| `"locale"` | supported code | `UserAuth.put_locale/2` (signed in: account language), cleared on sign-out | `Plugs.Locale` (endpoint, incl. error pages) |
| `"pseudo_locale"` | `true` | `POST /__test__/locale/pseudo` (test-route builds only) | `Plugs.Locale`, `UserAuth.on_mount` |

## 4. Interface text (catalogs)

| Side | Location | Shape |
|---|---|---|
| Server | `priv/gettext/<gettext>/LC_MESSAGES/{default,errors}.po` + `.pot` | Semantic msgid keys; plurals via `ngettext`; `%{name}` bindings. |
| Client | `assets/js/i18n/locales/<code>.json` (`en.json` renamed `en-US.json`), registered in `LOCALES` (`catalog.ts`) | Flat `"key": "text"` or `{one, other, …}` plural objects; `{name}` bindings. |

**Validation:** every key of the `.pot` has a non-empty msgstr in every configured
language; every client catalog has the same key set and plural shape, non-empty values;
`fretboard.note.*` values identical across languages. New keys added by this feature:
`account.language.{label,saved,saving,not_saved,announce}`, `format.ordinal.*`,
`page_title.*` gaps, and the 27 empty en msgstrs.

## 5. Team content translation (existing tables, new columns)

### `exercise_template_texts`

| Column | Type | Change |
|---|---|---|
| `exercise_id`, `language`, `name`, `instructions` | existing | — |
| `name_key` | `varchar(100) NOT NULL` | **New.** `NameKey.normalize(name)`; backfilled in the migration; written by `TeamContent` on every push. Used by library name search/order for template rows. |

### `gallery_plan_texts`

| Column | Type | Change |
|---|---|---|
| `gallery_plan_id`, `language`, `title`, `description` | existing | — |
| `search_text` | `text NOT NULL` | **New.** `NameKey.normalize(title <> " " <> description)`; backfilled; written on push. |
| `search_document` | `tsvector GENERATED ALWAYS AS (to_tsvector('simple', search_text)) STORED` | **New**, GIN index `gallery_plan_texts_search_index`. |

**Display rule (whole-item fallback):** for content language `L`, an item uses its `L` text
row if one exists, for **all** its text fields; otherwise its main-row (Portuguese)
columns. Fields are never mixed. Only items with a `pt` text are listed (existing rule), so
a fallback always exists.

**Copy rule:** `Plans.copy_ready_plan/4` copies the localized item (plan title,
`origin.source_title`, exercise `name`/`name_key`/`instructions`) for the copier's content
language; the copies are user content (no link to the text rows).

## 6. Relationships

```text
users.locale ──(code)──▶ Supported language ──(content)──▶ *_texts.language
exercises (team row, user_id NULL) 1 ──< exercise_template_texts (one per language)
gallery_plans 1 ──< gallery_plan_texts (one per language)
```
