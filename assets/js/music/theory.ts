// Music-theory helpers shared by the tablature editor and the practice view (data-model.md § 4).

export type Tuning = "standard" | "drop_d" | "half_step_down"

export const TUNINGS: readonly Tuning[] = ["standard", "drop_d", "half_step_down"]

const STRING_NAMES: Record<Tuning, readonly string[]> = {
  standard: ["e", "B", "G", "D", "A", "E"],
  drop_d: ["e", "B", "G", "D", "A", "D"],
  half_step_down: ["e♭", "B♭", "G♭", "D♭", "A♭", "E♭"],
}

/** Names of strings 1 → 6 (highest string first, drawn at the top). */
export function stringNames(tuning: Tuning): readonly string[] {
  return STRING_NAMES[tuning]
}
