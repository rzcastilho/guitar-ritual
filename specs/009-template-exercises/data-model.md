# Data Model: Team Template Exercises

**Feature**: `009-template-exercises` | **Plan**: [plan.md](./plan.md) | **Research**: [research.md](./research.md)

One migration (`mix ecto.gen.migration add_template_exercises`) alters `exercises` and creates
three tables. Nothing about plan blocks, sessions or tempo entries changes structurally: they
already reference `exercises(id)` (R-01).

---

## 1. `exercises` (altered) — own exercises **and** templates

| Column | Change | Type | Rule |
|---|---|---|---|
| `user_id` | **now nullable** | `binary_id` FK users, `ON DELETE CASCADE` | `NULL` for templates; set from `Scope` for own exercises (never cast) |
| `team_key` | **new** | `text NULL` | Templates only; `^[a-z0-9][a-z0-9-]{0,63}$`; immutable; never shown to users |
| `listed` | **new** | `boolean NOT NULL DEFAULT false` | Templates: `true` iff a `pt` text exists (R-02). Own exercises: always `false` (unused) |
| `name`, `name_key`, `instructions` | unchanged | | For templates: the **display copy** = `pt` text (R-01); written only by `Templates.apply_batch/2` |
| `category`, `default_duration_minutes`, `default_start_bpm`, `default_target_bpm` | unchanged | | Same checks apply to templates |
| `lock_version` | unchanged | | Bumped on each template update |
| `inserted_at` | unchanged | | Template creation time = first load; used as the 003 tie-breaker |

New constraints and indexes:

- `exercises_owner_xor_team_key` — `CHECK ((user_id IS NULL) = (team_key IS NOT NULL))`.
- `exercises_team_key_format` — `CHECK (team_key IS NULL OR team_key ~ '^[a-z0-9][a-z0-9-]{0,63}$')`.
- `exercises_team_key_index` — `UNIQUE (team_key) WHERE team_key IS NOT NULL`.
- `exercises_templates_listed_name_key_index` — `(name_key, inserted_at) WHERE user_id IS NULL AND listed` (R-13).

Schema (`GuitarRitual.Exercises.Exercise`): add `field :team_key, :string`,
`field :listed, :boolean, default: false`, `has_many :texts, TemplateText`. `changeset/2` keeps
casting none of `user_id`, `team_key`, `listed`. A new `template_changeset/2` (used only by
`Templates`) sets display columns and defaults from validated input. Helper
`Exercise.origin/1 → :template | :own` (derived from `team_key`; no column).

Derived states of a template:

```text
            load with pt                     load with en only
  (none) ───────────────▶ listed     (none) ───────────────▶ unlisted
                          │   ▲                                 │  ▲
       update without pt  │   │ update with pt                  │  │
                          ▼   │                                 ▼  │
                        unlisted (display = last pt text)    listed
```

`listed` gates every user path: list, search, count, plan picker, `/exercises/:id`,
`/exercises/new?template=`, add-block, tempo-log linking. Blocks that already reference an unlisted
template keep rendering its display copy (R-02).

## 2. `exercise_template_texts` (new) — per-language text

| Column | Type | Rule |
|---|---|---|
| `id` | `binary_id` PK | |
| `exercise_id` | FK `exercises`, `ON DELETE CASCADE`, `NOT NULL` | Must be a template row (enforced by the context; only `Templates` writes) |
| `language` | `varchar(5) NOT NULL` | `CHECK (language IN ('pt','en'))` |
| `name` | `text NOT NULL` | trimmed; `CHECK char_length(name) BETWEEN 1 AND 100` |
| `instructions` | `text NOT NULL DEFAULT ''` | as written (line breaks kept); `CHECK char_length(instructions) <= 10000` |
| `inserted_at`, `updated_at` | `utc_datetime_usec` | |

`UNIQUE (exercise_id, language)`. Full replacement on update: rows for languages not sent are
deleted (FR-016). Adding a language later = widen the check + add rows (FR-003).

## 3. `team_identities` (new)

| Column | Type | Rule |
|---|---|---|
| `id` | `binary_id` PK | Shown to administrators for revocation |
| `label` | `text NOT NULL` | 1–100 chars, names the person (e.g. "Ana Souza") |
| `token_hash` | `bytea NOT NULL UNIQUE` | SHA-256 of the token; plaintext never stored or logged |
| `expires_at` | `utc_datetime_usec NOT NULL` | grant time + N days, 1 ≤ N ≤ 365 (default 180) |
| `revoked_at` | `utc_datetime_usec NULL` | set once by `revoke_identity/1`; never cleared |
| `inserted_at`, `updated_at` | `utc_datetime_usec` | |

Valid iff `revoked_at IS NULL AND expires_at > now()`. Rows are never deleted. No relation to
`users`.

## 4. `template_changes` (new) — permanent change record

| Column | Type | Rule |
|---|---|---|
| `id` | `binary_id` PK | |
| `team_identity_id` | FK `team_identities`, `ON DELETE RESTRICT`, `NOT NULL` | |
| `identity_label` | `text NOT NULL` | copied from the identity at write time |
| `action` | `varchar(10) NOT NULL` | `CHECK (action IN ('load','update'))` |
| `template_key` | `text NOT NULL` | the template's team key (no FK: the record must outlive anything) |
| `inserted_at` | `utc_datetime_usec NOT NULL` | UTC; "when" |

Index `(template_key, inserted_at DESC)`. Trigger `template_changes_append_only`
(`BEFORE UPDATE OR DELETE … RAISE EXCEPTION`) makes rows immutable (R-05). Holds no user data.

## 5. Existing entities touched by behavior only

- **`plan_blocks`** (005): `exercise_id` may now point to a listed template. On creation the block
  copies `default_duration_minutes`, `default_start_bpm`, `default_target_bpm` from the template
  (existing code). Name, category and instructions are joined at read time, so team updates reach
  the block; block-owned values never change on template update.
- **`practice_tempo_entries`** (008): `exercise_id` may now point to a listed template; `user_id`
  is always the logger. The shown name is `coalesce(e.name, t.exercise_name)` (existing), i.e. the
  template's current Portuguese name. Templates are never deleted, so the link is never cleared.
- **Customized copy**: an ordinary `exercises` row with `user_id` set, `team_key NULL`; no column
  references its source template; no tempo entries move to it.

## 6. Validation rules (team input, `Templates.Input` embedded schema)

| Field | Rule | Error code |
|---|---|---|
| `key` | required, string, `^[a-z0-9][a-z0-9-]{0,63}$`, unique within the request | `key_invalid`, `key_duplicate` |
| `category` | one of `warm_up`, `technique`, `theory`, `repertoire`, `improvisation`, `ear_training` | `category_invalid` |
| `default_duration_minutes` | integer in {5, 10, …, 120} | `duration_invalid` |
| `default_start_bpm`, `default_target_bpm` | integer 40–240 | `tempo_invalid` |
| `texts` | object, ≥ 1 entry, keys ⊆ {`pt`,`en`} | `texts_required`, `language_unsupported` (message names the code) |
| `texts.<lang>.name` | required; trimmed; 1–100 codepoints | `name_required`, `name_too_long` |
| `texts.<lang>.instructions` | optional string; ≤ 10,000 codepoints; stored as written | `instructions_too_long` |
| unknown fields | refused | `field_unknown` |
| `templates` | array of 1–200 items | `templates_required`, `batch_too_large` |

Examples refused: duration `7`, tempo `241`, category `"jazz"`, `texts.pt.name = "   "`,
language `"es"`, key `"Chromatic_1"`.
