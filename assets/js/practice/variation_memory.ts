// The tablature variation a player chose in a practice block, kept per block for the session
// (contracts/practice-payload.md § 4). Every call is wrapped: a failing storage means "nothing
// stored", and the block opens on the first tablature.

const PREFIX = "fretmonk:variation:"

const key = (planId: string, day: string, blockId: string): string => `${PREFIX}${planId}:${day}:${blockId}`
const normalize = (label: string): string => label.trim().toLowerCase()

function storage(): Storage | undefined {
  try {
    return typeof sessionStorage === "undefined" ? undefined : sessionStorage
  } catch {
    return undefined
  }
}

/** The remembered index among `labels`; 0 when nothing is stored, the label is gone, or storage fails. */
export function remembered(planId: string, day: string, blockId: string, labels: (string | null)[]): number {
  try {
    const stored = storage()?.getItem(key(planId, day, blockId))
    if (!stored) return 0
    const index = labels.findIndex(label => label !== null && normalize(label) === stored)
    return index < 0 ? 0 : index
  } catch {
    return 0
  }
}

export function remember(planId: string, day: string, blockId: string, label: string): void {
  try {
    storage()?.setItem(key(planId, day, blockId), normalize(label))
  } catch {
    /* nothing stored: the block opens on the first tablature */
  }
}

/** Clears the keys of a day; called when the session summary is reached. */
export function forgetSession(planId: string, day: string): void {
  try {
    const store = storage()
    if (!store) return
    const prefix = `${PREFIX}${planId}:${day}:`
    const doomed: string[] = []
    for (let i = 0; i < store.length; i++) {
      const name = store.key(i)
      if (name?.startsWith(prefix)) doomed.push(name)
    }
    for (const name of doomed) store.removeItem(name)
  } catch {
    /* nothing to forget */
  }
}
