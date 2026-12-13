# 042 — Chord Editor And Box Root

Source: https://github.com/rzcastilho/guitar-ritual/issues/87

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #87

```markdown
Title: Chord editor and box: root and variation selects, suggested shapes, fingers row, notes or intervals
Labels: none

## Summary

The chord diagram design changed on December 13, 2026. The chord editor now starts from a root and a variation, suggests playable shapes, names what was drawn, and the chord box changed: notes or intervals inside the circles, fingers in a row below, and the starting fret as a number at the left.

*Updated on December 13 after a design revision: the "fingers" label mode and the caption under the box no longer exist.*

This builds on #79 (chord diagrams), whose implementation is in PR #85. Everything in #79 still holds except the row of common-chord chips, which is replaced. If #85 merges first, this issue is the difference; if not, the two can be done together.

**Design source:** PR #86, `docs/system-design/03-domain-components.md`, section 28 (28.7 has the chord tables and rules). Pictures: `screens/exercise-editor.png`, `screens/session.png`. Reference behavior: `screens/source/Exercicio.dc.html` and `Sessao.dc.html` (methods `chordTheory`, `chordPcs`, `chordVoicings`, `chordGuess`, `chordView`).

## 1. Data

- [ ] A chord stores `root` (one of twelve notes) and `variation` (one of the sixteen types in 28.7). Both are optional, so chords saved before this change stay valid.
- [ ] A finger value may be `T` (thumb) as well as 1 to 4.
- [ ] The exercise stores one chord label mode: notes (default) or intervals. A stored value of "fingers" from earlier work reads as notes.
- [ ] Customizing a template and publishing or copying a plan carry the new fields.

## 2. Chord box (03 §28.2, §28.3)

- [ ] Each circle shows the note name (sharps only) or the interval from the root, by label mode. The second reads "9" in add9 and 9. Finger numbers are no longer inside the circles.
- [ ] Fingers row under the box: six columns aligned with the strings; the finger (1 to 4, or T) under each fretted string; blank under open and muted strings and when no finger is set. The row keeps its height when empty.
- [ ] Remove the caption under the box ("first position", "from fret 5").
- [ ] When the starting fret is above 1, show it as a bare number at the left of the first row. Nothing at the first position, where the nut line is thick.
- [ ] An open string's marker above the box shows the note or interval; a muted string stays `×`.
- [ ] The root takes the accent color whenever the chord has a root: circles and an open root's marker.
- [ ] A chord with no root shows notes when intervals are asked for, and highlights nothing.
- [ ] New mini size (92 wide, 16 per row; plain circles, `○` for open strings, no text, fingers row or fret number) for suggested shapes.
- [ ] The text alternative states, per string, the state, the note or interval, then the finger when set (`chord.alt.string.open`, `.fretted`, `.finger`, `.thumb`).

## 3. Editor (03 §28.5)

- [ ] Remove "Start from a common chord" and its chips.
- [ ] Section head: label mode control "Show inside the notes" with Notes and Intervals. It applies to the box being drawn and to the chord cards, and marks the exercise as unsaved.
- [ ] Two native selects, Root and Variation. A new chord starts on C major. Changing either never moves notes already in the box.
- [ ] "Suggested shapes for [chord]": up to six buttons with a mini box and a caption ("open strings", "fret 5", "fret 5 · barre"). Choosing one copies notes, fingers, barre and starting fret into the box and leaves the name alone. The button matching the box is pressed. An empty list shows the sentence in `editor.chords.shapes.empty`.
- [ ] Name is automatic (root plus the variation's symbol) until the author types. Then a link "Back to the automatic name (Am7)" appears and restores it.
- [ ] Status line under the box: the distinct notes drawn and the recognized chord, or "no recognized name", or "No note marked yet." When the recognized chord differs from the selects or the name, a link "Use [name]" adopts root, variation and name.
- [ ] Finger chips gain T. Its accessible name is "Thumb". The chosen finger appears in the fingers row under the box.
- [ ] Under the editor box: the fingers row, then the line "Fingers below each string · 6th string on the left".
- [ ] "Clear" keeps root and variation and empties the rest.
- [ ] Editing a chord saved without a root opens it on C major; the status line then offers the recognized chord.

## 4. Session (03 §28.4)

- [ ] The "Chords" head gains the same two-option control on its right. It starts on the exercise's mode.
- [ ] Switching it changes only this session's view. It does not write to the exercise and is not remembered.

## 5. Chord logic (03 §28.7)

- [ ] The sixteen variations with their symbols, intervals and omittable tones, as in the table.
- [ ] Suggested shapes follow the listed rules: four-fret window, root in the bass on the 6th, 5th or 4th string, every sounding note a chord tone, required tones present, at most four fingers, barre detection, ranking and spread over the neck. The canvas source has a working implementation to port.
- [ ] Recognition tries the bass note first as the root and names slash chords ("C/G").
- [ ] Both run for standard tuning only.

Expected first suggestions, as a check: C `x32010`, G `320003`, D `xx0232`, Am `x02210`, Em `022000`, F `133211` with a barre, Am7 `x02010`, E7 `020100`, Cmaj7 `x32000`. Recognition: `x02210` is Am, `332010` is C/G, `xx0212` is D7.

## 6. Strings

- [ ] Add the 20 new keys from both catalogs (`editor.chords.labels.title`, `.labels.note`, `.labels.interval`, `.root`, `.quality`, `.quality.option`, `.shapes`, `.shapes.empty`, `.shape.*`, `.name.auto`, `.heard*`, `.finger.number`, `.finger.thumb`, `chord.alt.string.thumb`, `chord.power`).
- [ ] Remove `editor.chords.presets`, `editor.chords.caption.first` and `editor.chords.caption.from`.
- [ ] Reword `editor.chords.intro`, `editor.chords.error.empty`, `editor.chords.caption.orientation` and the `chord.alt.string.*` sentences, which now take a `{label}`.
- [ ] Variation names reuse the existing `chord.*` keys.

## Acceptance

- [ ] In the editor, choosing A and "Minor 7th" names the chord Am7 and lists shapes; choosing one fills the box; switching to Intervals shows 1, ♭3, 5, ♭7 with the roots in the accent. With the shape at fret 5, "5" shows at the left of the first row and the fingers show under the strings.
- [ ] Typing a name stops the automatic name; the link brings it back.
- [ ] Drawing `332010` by hand with the selects on C major shows "recognized as C/G" and offers "Use C/G".
- [ ] A chord saved before this change opens, displays in notes mode with its fingers below, and can be saved again.
- [ ] In the session, the control switches all boxes at once and the exercise is unchanged afterwards.
- [ ] Keyboard and screen reader: both selects, every shape button, the label control and the status line are reachable and named; the status line is announced politely.
- [ ] pt-BR and en-US both complete.

## Not in scope

Other tunings, left-handed mirror, more or fewer than five frets, more than one mark per string, and playing the chord back. They are listed as not designed.

## Known limits of the design

- Suggested fingerings are computed and have not been reviewed by a guitarist. Shapes further up the neck may carry unusual finger numbers.
- The pictures show the default state. The other states are described in `06-screens.md`, section on states the pictures do not show.


---
_Generated by [Claude Code](https://claude.ai/code)_
```

## Prerequisites

None
