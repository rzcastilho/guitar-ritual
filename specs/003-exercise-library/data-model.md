# Data Model: Exercise Library (003-exercise-library)

Phase 1 output of `/speckit-plan`. Builds on 002's `users` table and `GuitarRitual.Accounts.Scope`.
Decisions referenced as R-xx are in [research.md](./research.md).

## 1. `exercises` — schema `GuitarRitual.Exercises.Exercise`

One row per exercise in a user's personal library. Created by migration
`create_exercises` (generated with `mix ecto.gen.migration create_exercises`).

| Column | Type (PostgreSQL) | Null | Default | Ecto field | Rule / source |
|---|---|---|---|---|---|
| `id` | `uuid` PK | no | generated | `:binary_id` | Same PK convention as `users` |
| `user_id` | `uuid` FK → `users.id` `ON DELETE CASCADE` | no | — | `belongs_to :user` | Owner; set from `Scope`, **never cast** (FR-019) |
| `name` | `text` | no | — | `:string` | Trimmed; 1–100 characters, counted as Unicode code points (FR-008, R-03) |
| `name_key` | `text` | no | — | `:string` | `NameKey.normalize(name)`; set by changeset, never cast (R-04). `text`, not length-bounded: NFD can expand a name past 100 code points (e.g. Hangul syllables → jamo) |
| `category` | `varchar(20)` | no | — | `Ecto.Enum` | One of the six values (§ 2) |
| `default_duration_minutes` | `smallint` | no | — | `:integer` | In {5, 10, …, 120} |
| `default_start_bpm` | `smallint` | no | — | `:integer` | 40–240, whole number |
| `default_target_bpm` | `smallint` | no | — | `:integer` | 40–240, whole number; independent of start |
| `instructions` | `text` | no | `''` | `:string` | 0–10,000 characters, counted as Unicode code points, stored as typed |
| `lock_version` | `integer` | no | `1` | `:integer` | Optimistic lock (R-05); never cast |
| `inserted_at` | `timestamp(6)` | no | — | `utc_datetime_usec` | Created at |
| `updated_at` | `timestamp(6)` | no | — | `utc_datetime_usec` | Updated at |

### Constraints and indexes

- `CHECK (char_length(name) BETWEEN 1 AND 100)` — `exercises_name_length`
- `CHECK (category IN ('warm_up','technique','theory','repertoire','improvisation','ear_training'))` — `exercises_category_valid`
- `CHECK (default_duration_minutes BETWEEN 5 AND 120 AND default_duration_minutes % 5 = 0)` — `exercises_duration_valid`
- `CHECK (default_start_bpm BETWEEN 40 AND 240)` — `exercises_start_bpm_valid`
- `CHECK (default_target_bpm BETWEEN 40 AND 240)` — `exercises_target_bpm_valid`
- `CHECK (char_length(instructions) <= 10000)` — `exercises_instructions_length`
- Index `exercises_user_id_name_key_inserted_at_index` on `(user_id, name_key, inserted_at)` —
  listing order, search and duplicate lookups for one user (R-04, R-16).

`char_length` counts code points, and the changeset counts code points too
(`validate_length(..., count: :codepoints)`), so the changeset and the `CHECK` apply the same
rule: any value the changeset accepts also satisfies the check, and vice versa. Length-bearing
columns are `text` with no `varchar(n)` bound, so no length rule can raise an un-caught
"value too long" error; the named `CHECK` is the only database-side length rule. Each `CHECK` is
mirrored by `check_constraint/3` in the changeset, so a violation surfaces as a field error rather
than an exception.

### Changeset: `Exercise.changeset(exercise, attrs)`

Cast: `name, category, default_duration_minutes, default_start_bpm, default_target_bpm, instructions`.

1. `update_change(:name, &String.trim/1)`; `validate_required([:name, :category,
   :default_duration_minutes, :default_start_bpm, :default_target_bpm])`.
2. `validate_length(:name, max: 100, count: :codepoints)`;
   `validate_length(:instructions, max: 10_000, count: :codepoints)` (same unit as `char_length`).
3. `validate_inclusion(:default_duration_minutes, 5..120//5)`.
4. `validate_number(:default_start_bpm | :default_target_bpm, greater_than_or_equal_to: 40,
   less_than_or_equal_to: 240)`; a non-integer input (e.g. `60.5`) fails the cast and shows the
   "whole number" message.
5. `put_change(:name_key, NameKey.normalize(name))` when `name` is valid.
6. `optimistic_lock(:lock_version)` is added only by the update path (R-05).
7. `check_constraint` for each named constraint; `assoc_constraint(:user)`.

Validation messages are Gettext keys in the `errors` domain (examples in
[contracts/ui-screens.md](./contracts/ui-screens.md) § 3).

### Validation examples (SC-003)

| Input | Result |
|---|---|
| name `"   "` | refused: required |
| name of 101 chars after trim | refused: too long |
| name of 100 code points after trim, e.g. 50 × `"e\u0301"` (50 graphemes) | accepted; stored without error |
| name of 101 code points after trim, e.g. 50 × `"e\u0301"` + `"a"` (51 graphemes) | refused: too long, by the field (no exception) |
| name of 25 × `"👍🏽"` (25 graphemes, 50 code points) | accepted |
| name `"  Escalas maiores "` | stored as `"Escalas maiores"`, `name_key` `"escalas maiores"` |
| duration `0`, `3`, `7`, `125` | refused: duration |
| duration `5`, `120` | accepted |
| start `39`, `241` | refused: tempo range |
| start `60.5` | refused: whole number |
| start `200`, target `80` | accepted (independent) |
| instructions 10,001 chars | refused: too long |
| instructions `"a\n\nb"` | stored as typed |

### State transitions

```text
(none) --create_exercise--> stored(v=1)
stored(v=n) --update_exercise(expected=n)--> stored(v=n+1)
stored(v=n) --update_exercise(expected≠n)--> stored(v=n)   returns {:error, :stale, latest}
stored(v=n) --overwrite (expected=latest.v)--> stored(v=n+1)
stored(v=n) --delete_exercise--> (gone)                    no soft delete, no undo
(gone)      --update/delete--> (gone)                      returns {:error, :not_found}
```

## 2. Category — `GuitarRitual.Exercises.Category` (code, not a table)

Fixed ordered list; display order is the order below (used by the filter `<select>` and the editor
radio group).

| Value | Catalog key (name) | Color token (R-13) |
|---|---|---|
| `warm_up` | `exercise.category.warm_up` | `--color-category-warm-up` `#b45309` |
| `technique` | `exercise.category.technique` | `--color-category-technique` `#1d4ed8` |
| `theory` | `exercise.category.theory` | `--color-category-theory` `#6d28d9` |
| `repertoire` | `exercise.category.repertoire` | `--color-category-repertoire` `#047857` |
| `improvisation` | `exercise.category.improvisation` | `--color-category-improvisation` `#be123c` |
| `ear_training` | `exercise.category.ear_training` | `--color-category-ear-training` `#0e7490` |

Functions: `all/0`, `values/0`, `label/1` (Gettext lookup at render time), `css_token/1`,
`parse/1` (string → atom from the fixed list or `nil`; never `String.to_atom/1`).

## 3. Name key — `GuitarRitual.Exercises.NameKey` (pure function, R-04)

`normalize(string) :: String.t()` — trim → NFD → drop `\p{Mn}` → `String.downcase/1`.
Used for `name_key`, the search term and the duplicate check. Examples: `"  Escalas Maiores"` →
`"escalas maiores"`; `"ÉSCALA"` → `"escala"`; `"Ação"` → `"acao"`.

## 4. Exercise list query (in-memory value)

`Exercises.list_exercises(scope, opts)` options:

| Option | Type | Meaning |
|---|---|---|
| `:q` | `String.t() \| nil` | Normalised; blank → no condition; else `name_key LIKE %term%` (escaped) |
| `:category` | `atom \| nil` | `nil` = all categories |

Result: `[%Exercise{}]` ordered by `name_key, inserted_at, id`. `count_exercises(scope)` returns the
user's total M. The list screen shows `length(list)` as N.

## 5. Editor state (LiveView assigns, not persisted)

| Assign | Meaning |
|---|---|
| `exercise` | `%Exercise{}` being edited (`id: nil` for new) |
| `form` | `to_form(changeset)` |
| `lock_version` | Version this editor loaded or last saved (R-05) |
| `baseline` | Map of last stored values (or defaults) rendered as `data-baseline` JSON (R-09) |
| `save_state` | `:idle \| :saved \| :failed \| :stale \| :deleted_elsewhere` |
| `duplicate_name?` | Whether the last save matched another exercise's `name_key` |
| `list_params` | `%{"q" => …, "category" => …}` carried from the list for "Back to list" |
| `confirm` | `nil \| :delete \| :stale` — which dialog is open |

The client hook keeps one more piece of state, `dirty` (current form ≠ `baseline`).

## 6. Context API — `GuitarRitual.Exercises`

All functions take `%Scope{}` first and act only on `scope.user.id`. Full contract:
[contracts/exercises-context.md](./contracts/exercises-context.md).

## 7. Relationships

- `users 1 — * exercises` (cascade on user deletion; no user deletion exists yet).
- Later features attach material (004, wave 003), origin/copied-from (009, wave 006) and plan
  blocks (005) to `exercises.id`; none exist in this feature.
