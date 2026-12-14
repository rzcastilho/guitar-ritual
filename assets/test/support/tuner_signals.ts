/** Synthesized test signals for the tuner (research R-08). Deterministic: seeded PRNG. */

export type Rng = () => number

/** mulberry32: small seeded PRNG so every run sees the same noise. */
export function rng(seed = 1): Rng {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) >>> 0
    let t = a
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61)
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

const PARTIALS = 8
const DEFAULT_SECONDS = 1

export type PluckOptions = {
  seconds?: number
  seed?: number
  /** Peak amplitude of the harmonic part (before the attack burst and noise). */
  amplitude?: number
}

/**
 * A plucked-string-like tone at `f · 2^(cents/1200)`: 8 partials (amplitude 1/n), per-partial
 * exponential decay (faster for higher partials), a 5 ms filtered-noise attack burst and white
 * noise at about −40 dB.
 */
export function pluck(f: number, cents: number, sampleRate: number, options: PluckOptions = {}): Float32Array {
  const {seconds = DEFAULT_SECONDS, seed = 1, amplitude = 0.5} = options
  const n = Math.round(seconds * sampleRate)
  const out = new Float32Array(n)
  const random = rng(seed)
  const f0 = f * Math.pow(2, cents / 1200)
  const norm = Array.from({length: PARTIALS}, (_, i) => 1 / (i + 1)).reduce((a, b) => a + b, 0)

  for (let k = 1; k <= PARTIALS; k++) {
    const freq = f0 * k
    if (freq >= sampleRate / 2) break
    const decay = 1.5 + 2 * (k - 1) // 1/s
    const gain = amplitude / (k * norm)
    const w = (2 * Math.PI * freq) / sampleRate
    for (let i = 0; i < n; i++) out[i] += gain * Math.exp((-decay * i) / sampleRate) * Math.sin(w * i)
  }

  // 5 ms filtered-noise attack (one-pole low-pass of white noise).
  const attack = Math.min(n, Math.round(0.005 * sampleRate))
  let lp = 0
  for (let i = 0; i < attack; i++) {
    lp += 0.3 * ((random() * 2 - 1) - lp)
    out[i] += amplitude * 0.5 * lp * (1 - i / attack)
  }

  // −40 dB of white noise relative to the amplitude.
  const noise = amplitude * 0.01
  for (let i = 0; i < n; i++) out[i] += noise * (random() * 2 - 1)

  return out
}

export function silence(sampleRate: number, seconds = DEFAULT_SECONDS): Float32Array {
  return new Float32Array(Math.round(seconds * sampleRate))
}

export function whiteNoise(sampleRate: number, seconds = DEFAULT_SECONDS, amplitude = 0.1, seed = 2): Float32Array {
  const random = rng(seed)
  const out = new Float32Array(Math.round(seconds * sampleRate))
  for (let i = 0; i < out.length; i++) out[i] = amplitude * (random() * 2 - 1)
  return out
}

/** Pink noise by the Voss–McCartney algorithm (16 rows), scaled to peak ≈ `amplitude`. */
export function pinkNoise(sampleRate: number, seconds = DEFAULT_SECONDS, amplitude = 0.1, seed = 3): Float32Array {
  const random = rng(seed)
  const rows = 16
  const values = Array.from({length: rows}, () => random() * 2 - 1)
  let sum = values.reduce((a, b) => a + b, 0)
  const out = new Float32Array(Math.round(seconds * sampleRate))
  for (let i = 0; i < out.length; i++) {
    // Row index = number of trailing zeros of the counter; row 0 updates every sample.
    const c = i + 1
    const row = Math.min(rows - 1, 31 - Math.clz32(c & -c))
    sum -= values[row]
    values[row] = random() * 2 - 1
    sum += values[row]
    out[i] = (amplitude * (sum + (random() * 2 - 1))) / (rows + 1)
  }
  return out
}

/** Percussive clicks: decaying noise bursts (≈ 15 ms) at random intervals of 80–300 ms. */
export function clicks(sampleRate: number, seconds = DEFAULT_SECONDS, amplitude = 0.5, seed = 4): Float32Array {
  const random = rng(seed)
  const out = new Float32Array(Math.round(seconds * sampleRate))
  const burst = Math.round(0.015 * sampleRate)
  let at = Math.round(random() * 0.1 * sampleRate)
  while (at < out.length) {
    for (let i = 0; i < burst && at + i < out.length; i++) {
      out[at + i] += amplitude * (random() * 2 - 1) * Math.exp((-5 * i) / burst)
    }
    at += burst + Math.round((0.08 + random() * 0.22) * sampleRate)
  }
  return out
}

/** Splits `signal` into consecutive hops of `hop` samples (the trailing partial hop is dropped). */
export function hops(signal: Float32Array, hop = 512): Float32Array[] {
  const out: Float32Array[] = []
  for (let i = 0; i + hop <= signal.length; i += hop) out.push(signal.slice(i, i + hop))
  return out
}
