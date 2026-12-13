# 041 — Add Chord Diagrams And Move

Source: https://github.com/rzcastilho/guitar-ritual/issues/79

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #79

```markdown
Title: Add chord diagrams and move the fretboard to exercise material
Labels: none

## Goal

Apply the design changes documented in #78 to the application:

1. **Chord diagrams**: a new kind of exercise material. An author draws one or more chord boxes in the exercise editor; the player sees them during practice.
2. **Material and tools**: the fretboard diagram stops being a per-block tool and becomes exercise material. The only tools are metronome, tuner and recorder.

Depends on #78 being merged. Read first, in `docs/system-design/`:

- `03-domain-components.md` section 28 (Chord diagram), section 29 (Material and tools), section 27 (Session tools row), section 11 (fretboard, opening note)
- `06-screens.md` and the pictures `screens/session.png`, `screens/exercise-editor.png`, `screens/plan.png`, `screens/exercise-list.png`
- Design sources: `screens/source/Exercicio.dc.html` (section `sec-chords`), `Sessao.dc.html`, `Main.dc.html`

## Part 1: chord diagrams

### Data

- [ ] An exercise has an ordered list of chords. Each chord: name (required), starting fret (1 to 15), six strings from 6th to 1st each muted, open or fretted on one of five rows with an optional finger 1 to 4, and an optional barre (row and starting string; it runs to the 1st string). See section 28.1.
- [ ] Validation: a name, and at least one fretted note or a barre; one note per string; rows 1 to 5; fingers 1 to 4; barre starting string 6th to 2nd. Decide and document a maximum number of chords per exercise (the design does not set one).
- [ ] Migration for the new data. Existing exercises have no chords.
- [ ] Chords travel with the exercise everywhere an exercise is copied or serialized: customizing a template, copying a plan from the gallery, publishing a plan, the "Export my data" download, account deletion, and team content and its localization (chord names are not translated).

### Editor

- [ ] New section "Diagramas de acorde" between Tablatura and Braço da guitarra, per section 28.5:
  - common-chord presets C, G, D, Am, Em, F, Bm (shapes are in the design source);
  - name field and starting-fret stepper;
  - interactive box: every cell and every top marker is a 44-point button; pressing an empty cell places the string's note, pressing the note clears it to open, the top marker switches open and muted;
  - finger chips for the last note placed, disabled with a hint when none is selected;
  - barre toggle with its "At fret" and "From string" controls;
  - the two error messages, announced immediately;
  - "Add chord" / "Save chord" and "Clear" / "Cancel editing".
- [ ] List "Acordes deste exercício": cards with the small box, move earlier, move later, Edit and Remove; the card being edited takes the accent border; empty-state sentence.
- [ ] Editing chords marks the exercise as unsaved; chords are stored with the exercise's Save.
- [ ] Summary card: a "Acordes" row with the count or "Nenhum".

### Display

- [ ] One chord box component in three sizes (150, 190, up to 300 wide), drawn per section 28.2: 6th string on the left, nut as a thick line when the starting fret is 1, `○` and `×` markers, filled notes with finger numbers, barre pill under the notes, name above, position caption below. No data colors.
- [ ] Text alternative per section 28.3: the box is one image whose label states every string, using the `chord.alt.*` keys.
- [ ] Session: a "Acordes" block inside "Material do exercício", after the tablature and before the fretboard (section 28.4). Read-only.
- [ ] Exercise list: the material column counts chords ("3 acordes").
- [ ] Published plan view: decide whether the exercise summary line mentions chords, and apply it consistently with the list.

## Part 2: material and tools

- [ ] **Session.** Move the fretboard diagram from the tools card to the material card. Material order: tablature, chords, fretboard, video clips, audio. The fretboard shows only when the exercise has a diagram; remove the generic fallback scale.
- [ ] **Session tools card.** Three tools at most: metronome, tuner, recorder. Each tool well has a base width of 300 and a maximum of 520 (section 27).
- [ ] **Plan block editor.** Offer exactly three tool chips. Remove the fretboard chip.
- [ ] **Stored tool settings.** Blocks already saved with the fretboard switched on must keep working: ignore that value on read. Decide whether to also clean it from stored data, and say which in the pull request. Check the same for published plans in the gallery and for the data export format.
- [ ] **Editor copy.** The fretboard section's intro now reads "Desenho que aparece no material do exercício durante a prática."
- [ ] **Landing page.** The fact strip says 3 tools.
- [ ] **Strings.** Wire the 46 new keys and the two reworded ones from `docs/system-design/strings.*.json` into gettext for both languages. `tool.fretboard` can be removed from the app once nothing uses it.

## Decision to record in this issue

`06-screens.md` notes that the app shows tool **tabs** from two tools on, while the design shows **every tool at once** as cards. With three tools at most, either works. Choose one and update the docs or the app so they agree.

## Out of scope

- A free fretboard reference not tied to an exercise (it would be a real tool; not designed).
- Alternate tunings and a left-handed mirror for chord boxes.
- Chord shapes wider than five frets.
- Sound: playing a chord from its diagram.

## Acceptance criteria

- [ ] An author can add, edit, reorder and remove chords in an exercise, including one with a barre and one starting above the first fret, and they persist after Save and reload.
- [ ] In a session, an exercise with chords shows them in the material card with no tool switched on; an exercise without chords shows no chords block.
- [ ] An exercise with a fretboard diagram shows it in the material card; one without shows no fretboard.
- [ ] The plan block editor offers three tools, and a block saved earlier with the fretboard switched on opens and runs without error.
- [ ] Customizing a template and copying a gallery plan both carry the chords across; the data export includes them.
- [ ] Every chord box has a text alternative that states each string, and the editor's box can be operated with the keyboard alone.
- [ ] The editor, session, plan and exercise list match the pictures in `docs/system-design/screens/` at 1440 wide, and the chord section reflows without horizontal scrolling at phone width.
- [ ] Unit, integration and end-to-end suites pass, with new tests for chord validation, the editor interactions, the session material order, and reading old blocks that have the fretboard tool set.

## Suggested order

1. Merge #78.
2. Material and tools (part 2): it is a move and a removal, with no new data.
3. Chord data, validation and migration, with copy and export paths.
4. Chord box component and its text alternative.
5. Session and list display.
6. Editor section.


---
_Generated by [Claude Code](https://claude.ai/code)_
```

## Prerequisites

None
