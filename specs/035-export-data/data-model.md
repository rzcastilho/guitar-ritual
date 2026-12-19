# Data Model: Export my data

**Feature**: 035-export-data | **Date**: 2026-12-12 | **Plan**: [plan.md](plan.md)

This feature adds **no table, column or migration**. It reads existing tables and produces a
transient document that is never stored (FR-021). This file maps each section of the
document to its source, and lists the rules the builder applies. The exact JSON shape is in
[contracts/export-file.md](contracts/export-file.md).

## 1. Data export (transient)

| Attribute | Source | Rule |
|---|---|---|
| `format_version` | constant | Integer `1`. Bumped only by a change that breaks compatibility. |
| `generated_at` | `Fretmonk.Clock` | UTC, ISO 8601, second precision. |
| file name | `generated_at` | `fretmonk-data-YYYY-MM-DD.json`, UTC date (FR-018). |
| owner | `conn.assigns.current_scope.user` | Never taken from params, path or body (FR-011). |

Lifecycle: built in the request process, encoded, sent, then garbage-collected. There is no
state machine and nothing is persisted.

## 2. Source tables per section

### 2.1 `account` ← `users` (one row, the scope's user)

| Export key | Column | Notes |
|---|---|---|
| `name` | `name` | May be `null`. Verbatim. |
| `email` | `email` | The user's own email (spec assumption). |
| `photo_url` | `photo_url` | The stored address, not image data. May be `null`. |
| `language` | `locale` | `pt-BR` / `en-US`. |
| `theme` | `theme` | `system` / `dark` / `light`. |
| `session_end_animation` | `animate_session_end` | boolean |
| `sign_in_provider` | `provider` | `google` |
| `created_at` | `inserted_at` | ISO 8601 UTC |

**Excluded**: `id`, `provider_uid` (FR-005), `last_access_at`, `welcomed_at` (technical
markers the user does not see).

### 2.2 `exercises` ← `exercises` + `video_clips` + `audio_items`

Filter: `exercises.user_id = scope.user.id`. Templates (`user_id IS NULL`) are never
included (R-04). Order: `name_key, inserted_at, id`.

| Export key | Source | Notes |
|---|---|---|
| `id` | `exercises.id` | The user's own row id. Target of `plans[].blocks[].exercise_id`. |
| `name` | `name` | Verbatim. |
| `category` | `category` | English code. |
| `default_duration_minutes` | `default_duration_minutes` | integer |
| `default_start_bpm`, `default_target_bpm` | same | integer or `null` |
| `instructions` | `instructions` | Verbatim (may be `""`). |
| `tuning` | `tuning` | English code. |
| `tablature` | `tablatures->0` | `{time_signature, measures, notes[]}` of the **first** tablature, unchanged for existing readers (feature 049). `notes` is `[]` when empty. Each note is `{string, position, fret, muted, technique}`. |
| `tablatures[]` | `tablatures` (jsonb list, feature 049) | Additive. The complete ordered list, 1 to 8 elements, each `{position, label, tempo_hint, time_signature, measures, notes[]}`. `position` counts from 1; `label` and `tempo_hint` are `null` when not set. `format_version` stays 1. |
| `fretboard` | `fretboard` (jsonb) | The stored map as is, or `null`. |
| `video_clips[]` | `video_clips` by `position` | `{position, name, video_url, start_seconds, end_seconds, loop}`. `video_url` = `YoutubeLink.watch_url(video_id)`. |
| `audio_links[]` | `audio_items` by `position` | `{position, name, url, kind, start_seconds, end_seconds, loop}` |
| `origin` | `source_title`, `source_author` | `null` when `source_author` is `nil`. Otherwise `{title, author}`, with the author as shown (R-05). |
| `created_at`, `updated_at` | `inserted_at`, `updated_at` | ISO 8601 UTC |

**Excluded**: `user_id`, `name_key`, `lock_version`, `team_key`, `listed`, `source_key`,
`template_id` (internal keys), and `exercise_template_texts` (template translations,
not the user's data).

### 2.3 `plans` ← `plans` + `plan_blocks` (+ `exercises` for names)

Filter: `plans.user_id = scope.user.id`, active or not. Order: `inserted_at, id`.

| Export key | Source | Notes |
|---|---|---|
| `id` | `plans.id` | Own row id. |
| `name` | `name` | Verbatim. |
| `active` | `active` | boolean |
| `origin_kind` | `origin` | `own` / `gallery` |
| `origin` | `source_title`, `source_author` | Same rule as exercises. |
| `created_at` | `inserted_at` | ISO 8601 UTC |
| `blocks[]` | `plan_blocks` by `day, position` | See below. |

Block:

| Export key | Source | Notes |
|---|---|---|
| `weekday` | `day` | 1 (Monday) … 7 (Sunday) |
| `weekday_name` | `day` | `monday` … `sunday` (English code) |
| `position` | `position` | integer within the day |
| `exercise_name` | joined `exercises.name` | Template names localized to the user's content language through `Templates.localize/3`, as the Plan screen shows them. |
| `exercise_id` | `exercise_id` | Only when the joined exercise has `user_id = scope.user.id`. Otherwise `null` and no material is exported (spec edge case). |
| `duration_minutes`, `start_bpm`, `target_bpm` | same | integers (bpm may be `null`) |
| `tools` | `tools` | Array of English codes. |
| `notes` | `notes` | Verbatim (may be `""`). |

**Excluded**: `plan_changes` (undo journal, FR-020), `source_key`, block `id`.

### 2.4 `tempo_log` ← `practice_tempo_entries`

Filter: `user_id = scope.user.id AND deleted_at IS NULL` (FR-008). Order: `logged_at,
inserted_at`.

| Export key | Source |
|---|---|
| `exercise_name` | `exercise_name` (stored snapshot; still present when the exercise was deleted) |
| `exercise_id` | `exercise_id` when it is one of the user's exported exercises, else `null` |
| `bpm` | `bpm` |
| `logged_at` | `logged_at` (ISO 8601 UTC) |

### 2.5 `sessions` ← `practice_sessions` (+ `plans.name`)

Filter: `user_id = scope.user.id`. Order: `date, inserted_at`.

| Export key | Source | Notes |
|---|---|---|
| `date` | `date` | `YYYY-MM-DD` |
| `weekday`, `weekday_name` | `weekday` | as in blocks |
| `minutes` | `minutes` | integer |
| `block_count` | `block_count` | integer |
| `plan_name` | left join `plans.name` on `plan_id` (restricted to the same user) | `null` when the plan was deleted (`plan_id` is nilified on delete). |

### 2.6 Never read

`user_sessions` (sign-in tokens), `plan_changes`, `usage_events`, the practice day-state
table, `oban_jobs`, `gallery_*`, `team_*`, and other users' rows (FR-016, FR-020). The
Recorder's recordings live only in the browser's IndexedDB and are never on the server
(FR-009, Principle IV).

## 3. Validation and invariants

- Every query is scoped by `user_id = scope.user.id`. A builder test plants a second user
  with the same names and asserts that none of that user's ids, emails or names appear in the
  output (FR-011, FR-016, SC-004).
- The builder runs in a read-only, repeatable-read transaction: no write is possible
  (FR-017).
- The five sections are always present. Arrays are `[]` when empty (FR-010).
- Text is emitted verbatim. JSON escaping is limited to what JSON requires, so accents and
  emoji stay intact (FR-004).
