// The text alternative of a chord box (03 § 28.3, C-13): one sentence naming every string,
// with its note or interval (FR-011) and its finger when there is one.

import {t} from "../i18n/catalog"
import {formatOrdinal} from "../i18n/format"
import {stringLabel, type LabelMode} from "../music/chords"
import {realFret, stringNumber, type Chord} from "./model"

/** The phrase of one string, with real fret numbers. */
export function stringAlt(chord: Chord, index: number, mode: LabelMode = "notes"): string {
  const s = chord.strings[index]
  const string = formatOrdinal(stringNumber(index))
  if (!s || s.state === "muted") return t("chord.alt.string.muted", {string})
  const label = stringLabel(chord, index, mode)
  if (s.state === "open") return t("chord.alt.string.open", {string, label})
  const fret = realFret(chord.starting_fret, s.row)
  if (s.finger === "T") return t("chord.alt.string.thumb", {string, fret, label})
  return s.finger
    ? t("chord.alt.string.finger", {string, fret, label, finger: s.finger})
    : t("chord.alt.string.fretted", {string, fret, label})
}

/** "Am: 6th string muted; …; barre at fret 1". */
export function chordAlt(chord: Chord, mode: LabelMode = "notes"): string {
  const parts = chord.strings.map((_, i) => stringAlt(chord, i, mode))
  if (chord.barre) parts.push(t("chord.alt.barre", {fret: realFret(chord.starting_fret, chord.barre.row)}))
  return t("chord.alt", {name: chord.name, strings: parts.join("; ")})
}
