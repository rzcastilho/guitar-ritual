# Data model: Account tiers and one source for limits (057-account-tiers)

## 1. Stored: `users.tier` (changed table)

| Column | Type | Null | Default | Constraint |
|---|---|---|---|---|
| `tier` | `varchar(8)` | NOT NULL | `'pro'` | `users_tier_check`: `tier IN ('free','pro')` |

- Migration (one, generated with `mix ecto.gen.migration add_tier_to_users`): `alter table(:users)`
  add the column with the default, then `create constraint(:users, :users_tier_check, ...)`. The
  constant default fills every existing row with `pro` (FR-002, edge case "no tier recorded"); no
  backfill script. `down` drops the constraint and the column.
- Schema `Fretmonk.Accounts.User`: `field :tier, Ecto.Enum, values: [:free, :pro], default: :pro`.
- Write rules (FR-012, FR-018):
  - `:tier` is in no `cast/3` list of any `User` changeset.
  - `Accounts.upsert_user/5` does not list `:tier` in `on_conflict: {:replace, [...]}`; a new row
    takes the struct default `:pro` (and the column default if inserted by SQL).
  - No function in this feature writes `tier`; tests and seeds that need a Free account set it with
    `Repo.update_all` in test code only.
- Deletion: the column is on the user row, so deleting the account removes it (edge case); nothing
  is copied into gallery or plan data.
- Team and moderator roles live elsewhere and are not read by `Entitlements` (FR-018).

## 2. Code data: tier entitlements (`Fretmonk.Entitlements`)

One table per tier, held as module data. `limit` values are `non_neg_integer() | :unlimited`.

| Key | Meaning | Pro | Free |
|---|---|---|---|
| `:exercises` | own exercises | `:unlimited` | 30 |
| `:plans` | plans | 100 | 3 |
| `:active_plans` | active plans | 3 | 1 |
| `:clips_per_exercise` | video clips per exercise | 20 | 3 |
| `:audio_links_per_exercise` | audio links per exercise | 20 | 0 |
| `:tablatures_per_exercise` | tablature variations per exercise | 8 | 1 |
| `:kept_takes_per_exercise` | takes kept on the device | `:unlimited` | 1 |
| `:history_weeks` | weeks of history | `:unlimited` | 4 |

Capabilities (`true` = included):

| Capability | Pro | Free |
|---|---|---|
| `:clip_speed` | true | false |
| `:audio_speed` | true | false |
| `:add_backing_audio` | true | false |
| `:speed_trainer` | true | false |
| `:note_reader` | true | false |
| `:edit_fretboard_regions` | true | false |
| `:edit_caged` | true | false |
| `:edit_drawings` | true | false |
| `:view_fretboard_regions` | true | true |
| `:view_caged` | true | true |
| `:view_drawings` | true | true |

Validation rules:
- A check refuses only when `limit` is an integer and `count >= limit` (`Entitlements.within?/2`);
  `:unlimited` never refuses and is never passed to a message (edge case).
- Pro values equal today's behavior (FR-004); Free values apply to nobody (FR-006).
- Unknown or missing tier → Pro table, warning logged (R-05).
- Team content (templates, team gallery plans) → Pro table (`Entitlements.team_content/0`, FR-017).

## 3. Code data: safety limits

Same for every account (FR-007); read with `Entitlements.safety/1`.

| Key | Value | Enforced in |
|---|---|---|
| `:blocks_per_day` | 30 | `Plans`, `Gallery.PlanInput`; device copy `assets/js/plan/model.ts` |
| `:measures_per_tablature` | 16 | `Exercises.Tablature`; device copy `assets/js/tablature/model.ts` |
| `:take_ms` | 120 000 | device only `assets/js/practice/recorder_model.ts` |
| `:publications_per_window` | 5 | `Publications` |
| `:publication_window_s` | 86 400 | `Publications` |

Device copies are allowed by the spec clarification; an ExUnit test asserts they match (R-08).

## 4. Delivered to the device

| Screen | Element | Attribute | Value |
|---|---|---|---|
| Exercise editor (own exercise) | `#tablature-editor` | `data-max-tablatures` | account's `:tablatures_per_exercise` (8) |

The `TablatureEditor` hook stores it in `VariationsState.max`; `canAdd(state)` is
`state.items.length < state.max`. See `contracts/client-entitlements.md`.

## 5. Export: account section (changed)

The `account` object gains `"tier"` (string, `"free"` | `"pro"`), placed after `"sign_in_provider"`.
`format_version` stays `1`. See `contracts/export-account.md`.

## 6. State transitions

None in this feature. Every account is `pro` from delivery and stays `pro`; moving between tiers
belongs to 013-pro-subscription.
