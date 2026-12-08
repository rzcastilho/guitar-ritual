// Energy-threshold onset detection for the manual metronome measurement (quickstart § 6).
// Usage: node e2e/support/onsets.ts <recording.wav> --bpm 120
// Prints max |interval − expected| (ms) and the total drift against the ideal grid.
import { readFileSync } from "node:fs";

function parseWav(buffer: Buffer): { rate: number; samples: Float32Array } {
  if (buffer.toString("ascii", 0, 4) !== "RIFF" || buffer.toString("ascii", 8, 12) !== "WAVE") {
    throw new Error("not a RIFF/WAVE file");
  }
  let offset = 12;
  let channels = 1;
  let rate = 44100;
  let bits = 16;
  let format = 1;
  while (offset + 8 <= buffer.length) {
    const id = buffer.toString("ascii", offset, offset + 4);
    const size = buffer.readUInt32LE(offset + 4);
    const body = offset + 8;
    if (id === "fmt ") {
      format = buffer.readUInt16LE(body);
      channels = buffer.readUInt16LE(body + 2);
      rate = buffer.readUInt32LE(body + 4);
      bits = buffer.readUInt16LE(body + 14);
    } else if (id === "data") {
      const bytes = bits / 8;
      const frames = Math.floor(Math.min(size, buffer.length - body) / (bytes * channels));
      const samples = new Float32Array(frames);
      for (let i = 0; i < frames; i++) {
        let sum = 0;
        for (let c = 0; c < channels; c++) {
          const at = body + (i * channels + c) * bytes;
          if (format === 3 && bits === 32) sum += buffer.readFloatLE(at);
          else if (bits === 16) sum += buffer.readInt16LE(at) / 32768;
          else if (bits === 24) sum += buffer.readIntLE(at, 3) / 8388608;
          else if (bits === 32) sum += buffer.readInt32LE(at) / 2147483648;
          else throw new Error(`unsupported bit depth ${bits}`);
        }
        samples[i] = sum / channels;
      }
      return { rate, samples };
    }
    offset = body + size + (size % 2);
  }
  throw new Error("no data chunk");
}

/** Onset times in ms: the first window whose energy crosses the threshold after a quiet gap. */
export function detectOnsets(samples: Float32Array, rate: number, minGapMs: number): number[] {
  const window = Math.max(1, Math.round(rate * 0.001));
  const energy: number[] = [];
  for (let i = 0; i + window <= samples.length; i += window) {
    let sum = 0;
    for (let j = 0; j < window; j++) sum += samples[i + j] * samples[i + j];
    energy.push(sum / window);
  }
  const peak = Math.max(...energy);
  const threshold = peak * 0.05;
  const onsets: number[] = [];
  let last = -Infinity;
  energy.forEach((value, ms) => {
    if (value >= threshold && ms - last >= minGapMs) onsets.push(ms);
    if (value >= threshold) last = ms;
  });
  return onsets;
}

function main() {
  const args = process.argv.slice(2);
  const file = args.find((a) => !a.startsWith("--") && args[args.indexOf(a) - 1] !== "--bpm");
  const bpmAt = args.indexOf("--bpm");
  const bpm = bpmAt >= 0 ? Number(args[bpmAt + 1]) : NaN;
  if (!file || !Number.isFinite(bpm) || bpm <= 0) {
    console.error("usage: node e2e/support/onsets.ts <recording.wav> --bpm <bpm>");
    process.exit(2);
  }
  const { rate, samples } = parseWav(readFileSync(file));
  const expected = 60000 / bpm;
  const onsets = detectOnsets(samples, rate, expected * 0.5);
  if (onsets.length < 2) {
    console.error("fewer than two onsets found");
    process.exit(1);
  }
  let worst = 0;
  for (let i = 1; i < onsets.length; i++) worst = Math.max(worst, Math.abs(onsets[i] - onsets[i - 1] - expected));
  const drift = onsets[onsets.length - 1] - onsets[0] - (onsets.length - 1) * expected;
  console.log(`onsets: ${onsets.length}, expected interval: ${expected.toFixed(2)} ms`);
  console.log(`max |interval − expected|: ${worst.toFixed(2)} ms`);
  console.log(`total drift: ${drift.toFixed(2)} ms`);
}

if (process.argv[1]?.endsWith("onsets.ts")) main();
