import type { Page } from "@playwright/test";

export type FakeMicOptions = {
  /** `getUserMedia` rejects with a DOMException of this name (e.g. "NotAllowedError"). */
  reject?: string;
  /** Initial oscillator frequency in Hz (default 110). */
  frequency?: number;
};

export type FakeMicState = { calls: number };

/**
 * Replaces `navigator.mediaDevices.getUserMedia` before any page script runs. It resolves with a
 * MediaStream from an OscillatorNode, or rejects with the chosen DOMException name. The test
 * drives it through `window.__fmMic`: `setFrequency(hz)`, `silence()`, `disconnect()` (ends the
 * track, as unplugging does) and `calls` (the number of getUserMedia requests).
 */
export async function installFakeMicrophone(page: Page, options: FakeMicOptions = {}): Promise<void> {
  await page.addInitScript((opts: FakeMicOptions) => {
    type Fm = {
      calls: number;
      setFrequency(hz: number): void;
      silence(): void;
      disconnect(): void;
    };
    let ctx: AudioContext | null = null;
    let osc: OscillatorNode | null = null;
    let gain: GainNode | null = null;
    let track: MediaStreamTrack | null = null;
    let frequency = opts.frequency ?? 110;

    const fm: Fm = {
      calls: 0,
      setFrequency(hz: number) {
        frequency = hz;
        if (osc && ctx) osc.frequency.setValueAtTime(hz, ctx.currentTime);
        if (gain && ctx) gain.gain.setValueAtTime(0.5, ctx.currentTime);
      },
      silence() {
        if (gain && ctx) gain.gain.setValueAtTime(0, ctx.currentTime);
      },
      disconnect() {
        if (!track) return;
        track.stop();
        track.dispatchEvent(new Event("ended"));
      },
    };
    (window as unknown as { __fmMic: Fm }).__fmMic = fm;

    const getUserMedia = async (): Promise<MediaStream> => {
      fm.calls += 1;
      if (opts.reject) throw new DOMException("fake microphone failure", opts.reject);
      ctx = new AudioContext();
      osc = ctx.createOscillator();
      osc.type = "sawtooth";
      osc.frequency.value = frequency;
      gain = ctx.createGain();
      gain.gain.value = 0.5;
      const dest = ctx.createMediaStreamDestination();
      osc.connect(gain);
      gain.connect(dest);
      osc.start();
      track = dest.stream.getAudioTracks()[0];
      return dest.stream;
    };

    if (!navigator.mediaDevices) {
      Object.defineProperty(navigator, "mediaDevices", { value: {}, configurable: true });
    }
    navigator.mediaDevices.getUserMedia = getUserMedia;
  }, options);
}

/** Number of `getUserMedia` requests the page has made. */
export async function microphoneCalls(page: Page): Promise<number> {
  return page.evaluate(() => (window as unknown as { __fmMic: FakeMicState }).__fmMic.calls);
}

export async function setMicFrequency(page: Page, hz: number): Promise<void> {
  await page.evaluate((f) => (window as unknown as { __fmMic: { setFrequency(hz: number): void } }).__fmMic.setFrequency(f), hz);
}

export async function silenceMic(page: Page): Promise<void> {
  await page.evaluate(() => (window as unknown as { __fmMic: { silence(): void } }).__fmMic.silence());
}

export async function disconnectMic(page: Page): Promise<void> {
  await page.evaluate(() => (window as unknown as { __fmMic: { disconnect(): void } }).__fmMic.disconnect());
}
