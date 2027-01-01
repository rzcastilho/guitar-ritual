# Contract: Pro tools on each screen (Free account)

Pro accounts: none of the rows below render; behaviour is today's (FR-015).

| Screen | Control (existing id) | Free behaviour | Capability |
|---|---|---|---|
| Practice | metronome mode radio "Speed trainer" (`#metronome-mode`) | Pro tag; choosing it opens the explanation; mode stays Fixed, tempo unchanged | `speed_trainer` |
| Practice | clip player speed (`clip-player-speeds`) | Pro tag on the group; 1× selected; other options open the explanation, rate stays 1; play/loop/seek unchanged | `clip_speed` |
| Practice | audio player speed (`clip-player-speeds` in the audio player) | same as clip | `audio_speed` |
| Practice | Note Reader well (`#note-reader`) | Pro tag; "Start Note Reader" opens the explanation; no microphone request | `note_reader` |
| Plan | block chip `#block-note_reader` | off: Pro tag, opens the explanation, no `set_tool` sent; on: can be turned off | `note_reader` |
| Exercise editor | audio "Add" | Pro tag; opens the explanation instead of the add form | `add_backing_audio` |
| Exercise editor | audio row type toggle and loop chip | Pro tag; open the explanation; play and remove stay | `add_backing_audio` |
| Exercise editor | region options Fret range, CAGED shape, Notes per string (`#fretboard-region`) | Pro tag each; open the explanation; Whole neck free (removal) | `edit_fretboard_regions` / `edit_caged` |
| Exercise editor | stored region's steppers, shape and position | Pro tag; open the explanation | same |
| Exercise editor | Manual mode chip (diagram with no marks), mark-type palette, "Start from current scale/chord" | Pro tag; open the explanation; clicking an existing mark removes it; Clear available | `edit_drawings` |
| Exercise editor | save refused by `pro.error.*` | Neutral Limit-style notice, `role="alert"`, focus moved to it, typed values kept | — |

Never marked on any tier: timer, Fixed metronome, tuner, recorder, clip/audio play, loop, seek,
tempo log, scale/chord diagram controls, chords, tablature and its variations, progress, gallery
browse/copy/publish, data export, account deletion (FR-005).

Texts (Gettext domain `pro` on the server, `pro.*` keys in `assets/js/i18n/locales/{en-US,pt-BR}.json`):
`pro.tag` ("Pro" / "Pro"), `pro.explain.lead` ("Part of Pro." / "Parte do Pro."),
`pro.explain.<capability>` (one sentence each), `pro.close`, `pro.error.audio_changed`,
`pro.error.region_changed`, `pro.error.caged_changed`, `pro.error.drawing_changed`,
`pro.error.note_reader`, `pro.error.what_to_do` ("Remove it, or keep it as it was." /
"Remova ou mantenha como estava."). No price, purchase or trial wording.
