// McLeod Pitch Method detector (research R-01, R-05; contracts/tuner-engine.md § 2).

export const WINDOW = 2048
export const HOP = 512
export const MIN_HZ = 70
export const MAX_HZ = 1000
export const MIN_CLARITY = 0.9
export const SILENCE_RMS = 0.0056

/** Key-maximum threshold: the first peak at least this fraction of the highest one wins. */
const KEY_MAXIMUM = 0.93

export type PitchFrame = {frequency: number; clarity: number; rms: number; pitched: boolean}

const NO_PITCH = (rms: number): PitchFrame => ({frequency: 0, clarity: 0, rms, pitched: false})

// One NSDF buffer, grown on demand and reused by every window.
let nsdf = new Float64Array(0)

/**
 * Pitch of one window of mono samples; `pitched` follows data-model.md § 4. `maxHz` is the highest
 * frequency read as pitched: the tuner keeps `MAX_HZ`, Note Reader passes its own ceiling.
 */
export function detectPitch(samples: Float32Array, sampleRate: number, maxHz = MAX_HZ): PitchFrame {
  const n = samples.length
  let energy = 0
  for (let i = 0; i < n; i++) energy += samples[i] * samples[i]
  const rms = n === 0 ? 0 : Math.sqrt(energy / n)
  if (rms < SILENCE_RMS) return NO_PITCH(rms)

  const maxLag = Math.min(Math.ceil(sampleRate / MIN_HZ) + 2, n >> 1)
  if (maxLag < 4) return NO_PITCH(rms)
  if (nsdf.length < maxLag + 2) nsdf = new Float64Array(maxLag + 2)

  // NSDF: 2·r(τ) / m(τ), with m updated incrementally.
  let m = 2 * energy
  nsdf[0] = 1
  for (let tau = 1; tau <= maxLag + 1; tau++) {
    m -= samples[tau - 1] * samples[tau - 1] + samples[n - tau] * samples[n - tau]
    let r = 0
    for (let j = 0; j + tau < n; j++) r += samples[j] * samples[j + tau]
    nsdf[tau] = m > 1e-12 ? (2 * r) / m : 0
  }

  // Maximum of every positive region after the first negative stretch.
  const peaks: number[] = []
  let tau = 1
  while (tau <= maxLag && nsdf[tau] > 0) tau++
  while (tau <= maxLag) {
    while (tau <= maxLag && nsdf[tau] <= 0) tau++
    let best = -1
    while (tau <= maxLag && nsdf[tau] > 0) {
      if (best < 0 || nsdf[tau] > nsdf[best]) best = tau
      tau++
    }
    if (best > 0 && best < maxLag) peaks.push(best)
  }
  if (peaks.length === 0) return NO_PITCH(rms)

  let highest = 0
  for (const p of peaks) highest = Math.max(highest, nsdf[p])
  const chosen = peaks.find(p => nsdf[p] >= KEY_MAXIMUM * highest) as number

  // Parabolic interpolation of the chosen peak.
  const a = nsdf[chosen - 1]
  const b = nsdf[chosen]
  const c = nsdf[chosen + 1]
  const denominator = a - 2 * b + c
  const shift = denominator === 0 ? 0 : (0.5 * (a - c)) / denominator
  const lag = chosen + shift
  const clarity = Math.min(1, b - 0.25 * (a - c) * shift)
  const frequency = sampleRate / lag

  const pitched = clarity >= MIN_CLARITY && frequency >= MIN_HZ && frequency <= maxHz
  return {frequency, clarity, rms, pitched}
}
