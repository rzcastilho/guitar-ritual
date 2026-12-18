# Contract: Note Reader well (UI)

DOM, catalog keys, formats and accessibility of the Note Reader well on `/practice`, and of its
toggle on the plan screen. Built from `03-domain-components.md` §§ 9, 27, 29 and the new § 30,
`02-components.md` §§ 1, 8, 11, and `04-patterns.md` §§ 4.2–4.5, 5.3 (see [research.md](../research.md)
R-16).

## 1. Placement

- In the "Block tools" card, the well `practice-tool-note_reader` comes after the recorder's
  (order: metronome, tuner, recorder, Note Reader), with heading `h3#practice-tool-note_reader-heading`
  = `practice.tool.note_reader`.
- Shown only when the focused block's `tools` include `note_reader`; no exercise or owner needed.

## 2. DOM by phase

Root: `<section id="note-reader" class="note-reader" aria-labelledby="practice-tool-note_reader-heading" data-phase="…">`,
minimum height `--note-reader-panel-measure` in every phase. Always present inside it:
`<p id="note-reader-announce" class="practice-visually-hidden" role="status" aria-live="polite">`.

| Phase | Content (in order) |
|---|---|
| `explain` | `span.hero-microphone` (aria-hidden) · `p#note-reader-explanation` = `note_reader.permission.text` · `button#note-reader-allow.secondary-button` = `note_reader.permission.allow` |
| `start` | optional `p#note-reader-disconnected.notice.notice-neutral[role=status]` = `note_reader.disconnected.text` · display block (below) with the dash · `ol#note-reader-trail` (empty) · `button#note-reader-start.secondary-button` = `note_reader.start` |
| `starting` / `listening` | display block · optional `p#note-reader-ambient.notice.notice-neutral` = `note_reader.ambient` (listening only) · `ol#note-reader-trail` · `button#note-reader-stop.outline-button` = `note_reader.stop` |
| `error` | `div#note-reader-error.notice.notice-error[role=alert][data-cause=<cause>]` with title `note_reader.<cause>.title` and text `note_reader.<cause>.text` · `button#note-reader-retry.outline-button` = `note_reader.retry` |

**Display block** (painted per frame in place, no `aria-live`):

| Id | No reading | Reading |
|---|---|---|
| `output#note-reader-note` | `—` with class `note-reader-note-empty` | `formatNoteName(midi, spelling)`, e.g. `E2` |
| `p#note-reader-solfege` | hidden | `formatSolfegeName(…)`, e.g. `Mi 2`; rendered only when `showsSolfege()` |
| `p#note-reader-detail` | `note_reader.listening` ("Play a note") | `formatFrequency(hz)` · `formatCents(rounded)`, e.g. `82.4 Hz · 0 cents`; the separator is the spaced middle dot (`04-patterns.md` §5.3) |

`data-has-reading` on the section is `"true"` or `"false"`.

**Trail.** `<ol id="note-reader-trail" class="note-reader-trail" aria-label="{note_reader.trail_label}">`,
one `<li class="note-reader-trail-entry">` per entry, oldest first, text `formatNoteName(midi, spelling)`.
Kept visible with its entries while listening and after a reading clears; emptied on stop.

**Announcement.** When a note becomes stable and differs from the last announced note,
`#note-reader-announce` text becomes the main line, plus `", "` and the solfege line when
`showsSolfege()`. Nothing else writes to it.

## 3. Focus

| Action | Focus after |
|---|---|
| Allow / Start / Try again | `#note-reader-stop` |
| Stop | `#note-reader-start` |
| A new error | `#note-reader-retry` |
| Displaced by tuner or recorder | unchanged (stays on the control that was pressed) |

## 4. Catalog keys (en-US / pt-BR)

| Key | en-US | pt-BR |
|---|---|---|
| `practice.tool.note_reader` | Note Reader | Leitor de Notas |
| `plan.block.note_reader` | Note Reader | Leitor de Notas |
| `note_reader.permission.text` | Note Reader listens to your guitar through the microphone and shows which note you play. The sound is analyzed on this device and is neither recorded nor sent anywhere. | O Leitor de Notas ouve a guitarra pelo microfone e mostra a nota que você toca. O som é analisado neste dispositivo e não é gravado nem enviado. |
| `note_reader.permission.allow` | Allow microphone | Permitir microfone |
| `note_reader.start` | Start Note Reader | Iniciar Leitor de Notas |
| `note_reader.stop` | Stop Note Reader | Parar Leitor de Notas |
| `note_reader.retry` | Try again | Tentar de novo |
| `note_reader.listening` | Play a note | Toque uma nota |
| `note_reader.note` | {note}{octave} | {note}{octave} |
| `note_reader.solfege_name` | {syllable}{accidental} {octave} | {syllable}{accidental} {octave} |
| `note_reader.show_solfege` | (empty) | 1 |
| `note_reader.solfege.c` … `.b` | C, D, E, F, G, A, B | Dó, Ré, Mi, Fá, Sol, Lá, Si |
| `note_reader.cents` (plural: one/other) | {cents} cent / {cents} cents | {cents} cent / {cents} cents |
| `note_reader.trail_label` | Notes just played | Notas tocadas |
| `note_reader.ambient` | Sound from the metronome or from playback may interfere with the reading. | O som do metrônomo ou da reprodução pode atrapalhar a leitura. |
| `note_reader.disconnected.text` | The microphone was disconnected. Reconnect it and press Start Note Reader. | O microfone foi desconectado. Reconecte-o e toque em Iniciar Leitor de Notas. |
| `note_reader.denied.title` / `.text` | the tuner's wording | the tuner's wording |
| `note_reader.missing.title` / `.text` | the tuner's wording | the tuner's wording |
| `note_reader.in_use.title` / `.text` | the tuner's wording | the tuner's wording |
| `note_reader.unsupported.title` / `.text` | the tuner's wording | the tuner's wording |

The four error pairs copy the tuner's sentences (`tuner.denied.*` …) under Note Reader's keys, so
either tool can change its wording alone. Every key exists in both catalogs and in
`docs/system-design/strings.{en-US,pt-BR}.json`; `catalog.test.ts` checks parity.

## 5. Formats (`04-patterns.md` §5.3 rows added)

| Data | Format | en-US | pt-BR |
|---|---|---|---|
| Note with octave | letter name and scientific octave (client only: `formatNoteName`) | E2, D♯3 | E2, D♯3 |
| Solfege note | syllable, accidental, space, octave (client only: `formatSolfegeName`, shown in pt-BR) | — | Mi 2, Ré♯ 3 |
| Cents deviation | whole cents, `+` or `−` (U+2212), no sign at 0 (client only: `formatCents`) | +20 cents, −20 cents, 0 cents | +20 cents, −20 cents, 0 cents |

## 6. Styling (tokens only)

- Note: `--fm-font-size-numeral`, display 700, tabular figures, `--fm-color-text-primary`; empty dash
  `--fm-color-text-tertiary`.
- Solfege line: 16 weight 500, `--fm-color-text-secondary`. Detail line: 13, `--fm-color-text-tertiary`,
  tabular figures.
- Trail entry (new small mark, `02-components.md` §11): `--fm-color-bg-raised`, 1-point
  `--fm-color-border-subtle`, `--fm-radius-md`, 13 weight 600, tabular figures; entries wrap with
  the 8-point spacing token; the newest entry is not color-coded (order carries the meaning).
- Buttons are full width, height 48 (the tuner's action size). Under `prefers-reduced-motion` no
  transition applies.
- From 320 to 1920 points wide: no horizontal overflow; the trail wraps.

## 7. Plan screen toggle

`button#block-note_reader.chip[aria-pressed]` in the selected-block editor's tool chips, after
`#block-recorder`, label `plan.block.note_reader`. Same behavior and styling as the other three
chips (`02-components.md` §2.1).
