# Contract: stored configuration, form value and practice payload

Extends [022 exercises-context](../../022-fretboard-scales-and-chords/contracts/exercises-context.md),
[022 editor-form](../../022-fretboard-scales-and-chords/contracts/editor-form.md) and
[022 practice-payload](../../022-fretboard-scales-and-chords/contracts/practice-payload.md).
Field rules: [data-model.md](../data-model.md) § 2–3.

## 1. Form value `exercise[fretboard]`

Unchanged transport: `"blank"` or the compact JSON of the normalized configuration, written by the
`FretboardEditor` hook into the hidden input and submitted by the existing explicit Save. The JSON
now has eleven keys, the last being `region`:

```json
{"mode":"scale","root":9,"scale":"minor","chord":"major","chord_root":9,"extras":[],
 "highlights":[0],"strings":[true,true,true,true,true,true],"label":"interval","mirrored":false,
 "region":{"kind":"caged","from":0,"to":17,"shape":"A","position":1}}
```

## 2. Server acceptance (`Fretboard.decode/1` → `Exercise` changeset)

| Input | Result |
|---|---|
| ten 022 keys, no `region` | accepted; default region stored (R-02) |
| eleven keys, valid region | accepted; stored as given after 022 normalization |
| `region.kind = "manual"` or any unknown kind | refused |
| `from`/`to` = −1, 18, 3.5, `"3"` | refused |
| `from = 9, to = 4` | refused |
| `shape = "B"` | refused |
| `position` 0, 8, `"2"` | refused |
| region with a missing or extra sub-key, or not an object | refused |
| `kind = "nps"` and `mode = "chord"` or `"both"` | refused |
| `kind = "nps"`, `scale = "blues"` | refused |
| `kind = "nps"`, pentatonic, `position = 6` | refused |
| `kind = "frets"`, pentatonic, `position = 7` (not applicable) | accepted, stored as given |
| `kind = "caged"`, `mode = "both"` | accepted |

Refusal: the whole save fails with the 022 error on `:fretboard` (`fretboard.error.invalid`,
shown in `#fretboard-error`); nothing is partly stored. Ownership and the stale-tab check are the
022 behavior (the region is inside the exercise row, covered by `lock_version`).

## 3. Editor round trip

- `#fretboard-editor[data-initial]` carries the stored map (with `region`) as JSON; the hook builds
  the state with `fromPayload`.
- After Save the LiveView pushes `fretboard:stored` with the stored value (022); the hook adopts it
  and the baseline is reset, so a reopened editor shows the same kind, frets, shape and position
  (SC-004).
- The leave guard (`beforeunload` and in-app navigation) treats region changes, including an
  automatic fallback, as unsaved (dirty by serialized value).

## 4. Practice payload

`load` reply per block: `fretboard` = stored map plus `"tuning"` (022 `to_payload/2`), now including
`region`. The session builds the state with `fromPayload` (default region if absent), filters
positions by region and crops. No new request, no new event; everything works offline after load.

## 5. Copies and gallery

`Plans.insert_copy/2` and `Gallery` copy the `fretboard` jsonb verbatim, so the region travels with
the copy and is independent of the source row (FR-013). Templates stay Blank (022 scope).
