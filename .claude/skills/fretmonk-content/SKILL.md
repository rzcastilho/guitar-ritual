---
name: fretmonk-content
description: Author Fretmonk team content — exercise templates and ready-made practice plans for the gallery — as validated JSON under priv/content/. Use whenever the user wants to create, generate, extend, translate or fix exercise templates, practice plans, weekly routines, or a study program built from a method, book, course or video (e.g. "make a plan for sweep picking", "add templates for the CAGED chords", "turn this YouTube lesson into exercises", "a 30-minute beginner routine"), and whenever a `mix content.push` / `PUT /team/content` answer reports errors to fix. Use it even when the user only says "exercise" or "plan" without naming JSON or the team API.
---

# Fretmonk content: exercise templates and ready-made plans

Team content is JSON sent through one audited operation (`PUT /team/content`). There is no admin
screen. A **template** is a reusable exercise (texts, default tempo, optional material: tablature,
diagram, chords, clips, audio). A **ready-made plan** is a week of **blocks**, each block pointing
at a template by key. Users copy plans from the gallery, so what you write here is what a
guitarist reads with the instrument in hand.

The job has two halves, and both matter: the JSON must pass the server's validators, and the
content must be worth practicing.

## Workflow

1. **Understand the request.** What is being taught, to which level, how many days a week and
   minutes a day? If the user gave a source (book, course, video list), work from it. Ask only
   for what you cannot reasonably choose; state the choices you made in the final summary.
2. **See what exists.** Read the keys and names in `priv/content/*.json` (a short `python3 -c`
   or `jq` listing is enough; do not dump the files). Reuse an existing template in a plan
   rather than writing a near-duplicate, and never reuse a key for different content: pushing
   an existing key **replaces** that template for every future copy.
3. **Design before writing.** List the templates (key, category, tempo range) and the week grid
   (day → blocks → minutes). Check it against "What makes good content" below.
4. **Write one file** `priv/content/<topic>.json` holding `templates` and/or `plans`. A plan and
   the new templates it needs belong in the same file, so one push is all-or-nothing
   (`priv/content/rock-discipline.json` is the model). Do not edit `templates.json` or
   `plans.json` unless asked: they are the starter set and tests read them.
   Shapes and limits: `references/schema.md`; a validated template for every material shape:
   `references/examples.json`. Read both before writing material (tablature, fretboard,
   chords); those validators answer only "is not valid", so guessing is slow.
5. **Validate offline** (no server, no database; uses the app's own validator modules):

       mix run --no-start .claude/skills/fretmonk-content/scripts/validate.exs priv/content/<topic>.json

   Fix every `ERROR`, read every `WARN`, and compare the `INFO` minutes-per-day line with what
   the plan's description promises. Repeat until it prints `OK`. Beyond the server's rules it
   checks the materials of each template against each other (`material_mismatch`, see
   "Materials agree with each other"); then do the by-eye checks of that section, which no
   script can make.
6. **Report, do not push.** Summarize templates and the week grid, and give the push command
   (`FRETMONK_TEAM_TOKEN=… mix content.push priv/content/<topic>.json [--url …]`). Pushing
   changes what every user sees in the gallery and writes a permanent audit record, so run it
   only when the user asks, and never against a non-local `--url` without an explicit go-ahead.
   Details of the operation: `docs/operations/team-content.md`.

When fixing errors from a real push, the error line is `<section> <key> <field> <code>: <message>`;
`field` is a path into the item (`blocks[3].template`, `clips.0.end_seconds`). Fix all of them and
resend the whole file: nothing was applied.

## What makes good content

**Texts are bilingual and written, not translated word by word.** Always send `pt` (Brazilian
Portuguese) and `en`. A plan without `pt` is hidden from the gallery; a template without a `pt`
name cannot be referenced by a plan. Use the guitar vocabulary a Brazilian teacher uses
(palhetada alternada, ligados, casa, traste, pestana, andamento), not literal renderings.

**Instructions follow a fixed rhythm**, one idea per line, separated by `\n`:

    <what to play, concretely: strings, frets, fingering, pattern>
    <what it develops and why it is in the routine>
    <how to practice it: what to listen for, the common mistake, when to raise the tempo>

For a method-based template the house style is labelled lines (`O que desenvolve:` / `What it
builds:`, `Ouça:` / `Listen for:`, `Erros comuns:` / `Common mistakes:`), as in
`rock-discipline.json`. Keep names short (they are list rows) and specific: "Legato: hammer-on e
pull-off" tells more than "Exercício de técnica 2".

**Tempo is a promise.** `default_start_bpm` is a tempo at which the target level can play the
exercise clean on day one; `default_target_bpm` is a reachable goal for some weeks of work, not a
virtuoso figure. Start ≤ target. In a plan, a block may override both: use that to progress across
the week (same template, +5–10 bpm later in the week) instead of cloning the template.

**A day is a session with a shape**: warm-up first (5–10 min), the demanding technical work while
the hands are fresh, then application (repertoire, improvisation). Durations are multiples of 5.
Rough sizes: beginner 15–30 min/day on 3–5 days, intermediate 30–60, advanced 45–90. Leave rest
days for beginners; day 1 is Monday. Rotate focus across the week instead of repeating one
identical day seven times, and make the description say what the week actually contains (days,
minutes, the idea of the rotation), because the validator prints the real numbers and they should
match.

**Material earns its place.** Each piece answers one question the text answers badly; add it
for that reason, not to fill the template. A wrong tab or chord is worse than none: write only
what you can state note by note. `references/examples.json` has one validated template per
shape below — copy the shape from there, not from memory.

- **Tablature** — when the pattern is easier read than described. Keep it to the core pattern
  (1–2 measures), not a transcription.
- **Tablature variations** (`tablatures`) — when one exercise has a few forms practiced in the
  same block: ascending/descending, picked/legato, two string sets, a slow and a fast subdivision.
  Use `tempo_hint` only when a variation needs a different tempo from the block. Labels are one
  text for both languages, so keep them short and language-neutral where possible ("Asc", "Box 2",
  "3 NPS"); otherwise write them in Portuguese, the gallery's required language. If the forms
  deserve separate tempo tracking, they are separate templates instead.
- **Fretboard diagram** — for where the notes are, not when to play them. `scale` mode with a
  `caged`/`nps`/`frets` region for a scale position; `chord` for an arpeggio; `both` for
  "this scale over this chord" (chord tones in `highlights`); `manual` with `marks` only when no
  scale or chord id describes the shape. One diagram per template: five positions are five
  templates, or one template showing the whole neck.
- **Chords** — for any exercise about grips or changes; up to 12, in the order they are played.
  Under a barre, write every string the barre sounds as `fretted` on the barre's row with
  finger 1. Set `root`/`variation` when the grip is one of the listed qualities, and name slash
  or altered chords in `name`. `chord_label_mode: "intervals"` suits theory templates (which tone
  is the third), `notes` suits everything else.
- **Tuning** — `standard` unless the exercise needs the other tuning to exist (drop-D riffs,
  half-step-down repertoire). Tab, chords and diagram are read in that tuning, and the user has
  to retune to practice, so do not mix tunings inside one plan day without a reason, and say the
  tuning in the first line of the instructions.
- **Clips** (YouTube) — a demonstration to watch; trim with `start_seconds`/`end_seconds` to the
  part that shows this exercise, and `loop` a short phrase meant to be played along with.
- **Audio** — `backing` for something to play over (improvisation, repertoire, rhythm; usually
  `loop: true`, and put key and tempo in `name`), `reference` for how the exercise should sound.
  A backing track fixes the tempo: set the template's start and target bpm to match it, and do
  not give the block the metronome tool against it.

**Materials agree with each other.** A template's tab, diagram, chords and text are one lesson
seen from different sides; the user reads them together, so any disagreement looks like a
mistake in the user's playing. Design them together: choose the key, root, chord qualities and
neck region first, then write every material from that one choice.

- **Tab ↔ diagram**: every tab note, in every variation, is drawn by the diagram: its pitch is in
  the scale/chord (plus `extras`), its string is shown in `strings`, its fret is inside a
  `whole`/`frets` region (diagrams draw frets 0–17; notes above are fine when the region reaches
  the 17th), and in `manual` mode it has a mark. When variations differ in key or quality, do
  not let the diagram show only one of them: put the variations in the same key (same root on
  another string or position), add the other quality's tones as `extras` (the minor 3rd for a
  major/minor pair, `[3, 6]` for major/minor/diminished), or split the template.
- **Chords ↔ their own names**: a grip with `root`/`variation` sounds exactly that chord (all
  tones except an omittable 5th, nothing else); a slash chord names its bass in `name`.
- **Chords ↔ tab**: every chord the tab stacks (three or more notes on one slot) is one of the
  template's grips, and the grips are listed in the order the tab plays them.
- **Chords ↔ diagram**: every note a grip sounds is in the diagram's note set.
- **Tuning**: tab, diagram and chords are all read in the template's `tuning`.
- **Text ↔ material** (by eye): the key, strings, frets, root positions and fingering the
  instructions name are the ones the material shows; a sentence about the diagram ("the diagram
  shows G major and the minor 3rd") matches its mode, root, extras and region; the diagram
  `name` and tab labels name what they show. A `caged`/`nps` region's window is drawn by the
  app from shape and position: check by eye that the tab stays inside it.

The validator checks every point except the last one and reports each as
`ERROR templates <key> material_mismatch: …`; the server accepts such a file, so the skill's
validator is the only guard.

**Other people's work.** For a published method, song or lesson: write original text, reference
the source by part/topic, never transcribe its notation or copy its wording, and say in the
instructions that the user needs their own copy (see the last line of each `rock-discipline`
text). Clips and audio must be links that really exist — only use URLs and timestamps the user gave
or that you verified; never invent a video id or a file address, and never reuse the placeholder
links of `references/examples.json`. If you have none, leave the field out and say so.

## Minimal example

```json
{
  "templates": [
    {
      "key": "spider-walk-1-3-2-4",
      "category": "warm_up",
      "default_duration_minutes": 5,
      "default_start_bpm": 60,
      "default_target_bpm": 90,
      "texts": {
        "pt": { "name": "Aranha 1-3-2-4", "instructions": "Toque 1-3-2-4 em cada corda, um dedo por casa, da 6ª à 1ª corda e de volta.\nDesenvolve a independência entre os dedos 2 e 3, os que mais andam juntos.\nMantenha os dedos perto das cordas; só suba o andamento com todas as notas iguais." },
        "en": { "name": "Spider walk 1-3-2-4", "instructions": "Play 1-3-2-4 on each string, one finger per fret, from the 6th to the 1st string and back.\nBuilds independence between fingers 2 and 3, the pair that most wants to move together.\nKeep the fingers close to the strings; raise the tempo only when every note sounds the same." }
      },
      "tablature": { "signature": "4/4", "measures": 1,
        "notes": [[6, 1, 1, null], [6, 5, 3, null], [6, 9, 2, null], [6, 13, 4, null]] }
    }
  ],
  "plans": [
    {
      "key": "finger-independence-week",
      "level": "beginner",
      "topics": ["technique"],
      "texts": {
        "pt": { "title": "Independência dos dedos", "description": "Três dias por semana, 15 minutos por dia: …" },
        "en": { "title": "Finger independence", "description": "Three days a week, 15 minutes a day: …" }
      },
      "blocks": [
        { "template": "spider-walk-1-3-2-4", "day": 1, "position": 1, "duration_minutes": 5, "start_bpm": 60, "target_bpm": 80, "tools": ["metronome"] },
        { "template": "chromatic-1-2-3-4", "day": 1, "position": 2, "duration_minutes": 10, "start_bpm": 60, "target_bpm": 90, "tools": ["metronome"] }
      ]
    }
  ]
}
```

(`chromatic-1-2-3-4` lives in `priv/content/templates.json`; the validator treats every other
file in `priv/content/` as already loaded. If a referenced template is new, it must be in the
same file.)
