# Contract: server contexts (Exercises, Plans)

Elixir API changes this feature makes. Every public function keeps taking `%Scope{}` first and
touching only the scope user's rows. Data shapes: [data-model.md](../data-model.md).

## 1. `Fretmonk.Exercises`

| Function | Change |
|---|---|
| `get_exercise(scope, id)` | preloads `[:clips, :audio_items]` (audio in `position` order) |
| `create_exercise(scope, attrs)` | accepts `"audio_items"` (map of index → item params); returned exercise preloads `audio_items` |
| `update_exercise(scope, id, version, attrs)` | same; `"audio_items"` absent → stored list untouched; present (even `%{}`) → list replaced whole in the same statement set as the exercise row; version always bumps; stale → `{:error, :stale, latest}` with `latest.audio_items` loaded |
| `list_exercises/2`, `list_library/2` | each row gains `audio_count :: non_neg_integer()` (correlated subquery, never loads rows) |
| `delete_exercise/2` | unchanged; audio rows go with the exercise (`ON DELETE CASCADE`) |

Errors on `audio_items` come back as nested changeset errors with the keys in data-model § 2;
more than 20 items → `audio_items: "audio.error.limit"`.

### Item params accepted in `"audio_items"`

```elixir
%{"0" => %{"key" => "a-…", "url" => "https://site.com/a.mp3", "start_seconds" => "30",
           "end_seconds" => "", "name" => "", "kind" => "backing"}}
```

`key` is ignored by the schema (draft identity only). Empty `start_seconds`/`end_seconds`/`name`
→ `nil`. `kind` ∈ `"backing" | "reference"`.

## 2. `Fretmonk.Exercises.AudioLink` and `AudioInput`

```elixir
@spec AudioLink.validate(term()) :: {:ok, String.t()} | {:error, :required | :invalid | :too_long}
@spec AudioLink.domain(String.t()) :: String.t()
@spec AudioInput.changeset(map()) :: Ecto.Changeset.t()
@spec AudioInput.apply(Ecto.Changeset.t()) ::
        {:ok, %{url: String.t(), start_seconds: integer() | nil,
                end_seconds: integer() | nil, name: String.t() | nil}}
        | {:error, Ecto.Changeset.t()}
```

Acceptance table (`validate/1`) — each row is an ExUnit case:

| Input | Result |
|---|---|
| `"  https://site.com/track.mp3  "` | `{:ok, "https://site.com/track.mp3"}` |
| `"HTTPS://Site.com/a.mp3?x=1#t"` | `{:ok, …as typed}` |
| `"https://cdn.site.com/ä.mp3"` | `{:ok, …}` (non-ASCII path allowed) |
| `"https://xn--bcher-kva.example/a.mp3"` | `{:ok, …}` |
| `""`, `"   "`, `nil` | `{:error, :required}` |
| 2,049-codepoint https URL | `{:error, :too_long}` |
| `www.site.com/track.mp3`, `site.com/a.mp3`, `http://site.com/a.mp3`, `ftp://site.com/a`, `javascript:alert(1)`, `data:audio/mp3;base64,AA`, `https://`, `https:///a.mp3`, `//site.com/a.mp3`, `https://user:pass@site.com/a.mp3`, `https://site.com/a b.mp3`, `https://bücher.example/a.mp3` | `{:error, :invalid}` |

`domain/1`: `https://WWW.Site.com:8443/a.mp3` → `site.com`; `https://cdn.site.com/a.mp3` →
`cdn.site.com`; `https://www.www.site.com/` → `www.site.com`.

## 3. `Fretmonk.Plans`

| Function | Change |
|---|---|
| `day_blocks(scope, …)` | every block gains `audio: [item]` (data-model § 7), one grouped query, only for the scope's own plan blocks |
| `copy_ready_plan/4` (`insert_copy/2`) | copies every `audio_items` row of the copied templates to the new exercises (same `position`, `url`, times, `name`, `kind`; new ids) in the same transaction, after `copy_clips/2` |
| `duplicate_plan/3` | unchanged; blocks point at the same exercises, so the audio is the same |

## 4. Web component helpers (`FretmonkWeb.ExerciseComponents`)

```elixir
@spec material_text(%{clips: non_neg_integer(), audio: non_neg_integer(),
                      tablature?: boolean(), fretboard?: boolean()}) :: String.t()
```

Parts in order videos · audio · tablature · fretboard, joined by `exercise.material.separator`;
none → `exercise.material.instructions_only`. Called by `exercise_row/1` with
`clip_count`, `audio_count`, `has_tablature`, `has_fretboard`.

## 5. Logging

`config :phoenix, :filter_parameters` adds `"audio_items"` and `"audio"`. No new log line
contains a URL or a name; `exercises_logging_test.exs` sentinel extended with an audio URL and
name.
