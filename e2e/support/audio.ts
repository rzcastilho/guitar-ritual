import type { Page } from "@playwright/test";

export const AUDIO_HOST = "https://audio.fretmonk.test";

/** A short silent mono 8 kHz 16-bit PCM WAV, generated in memory. */
export function silentWav(seconds = 2): Buffer {
  const rate = 8000;
  const samples = rate * seconds;
  const data = samples * 2;
  const buf = Buffer.alloc(44 + data);
  buf.write("RIFF", 0);
  buf.writeUInt32LE(36 + data, 4);
  buf.write("WAVE", 8);
  buf.write("fmt ", 12);
  buf.writeUInt32LE(16, 16);
  buf.writeUInt16LE(1, 20);
  buf.writeUInt16LE(1, 22);
  buf.writeUInt32LE(rate, 24);
  buf.writeUInt32LE(rate * 2, 28);
  buf.writeUInt16LE(2, 32);
  buf.writeUInt16LE(16, 34);
  buf.write("data", 36);
  buf.writeUInt32LE(data, 40);
  return buf;
}

/**
 * Every `audio.fretmonk.test` URL answers with a playable WAV of `seconds`. Byte ranges are
 * honored like a real host does: without them the browser cannot seek, so a start time would
 * never be reached.
 */
export async function installPlayableHost(page: Page, seconds = 2) {
  const wav = silentWav(seconds);
  await page.route(`${AUDIO_HOST}/**`, (route) => {
    const range = /^bytes=(\d*)-(\d*)$/.exec(route.request().headers()["range"] ?? "");
    if (!range) {
      return route.fulfill({
        status: 200,
        contentType: "audio/wav",
        headers: { "accept-ranges": "bytes" },
        body: wav,
      });
    }
    const first = range[1] === "" ? 0 : Number(range[1]);
    const last = range[2] === "" ? wav.length - 1 : Math.min(Number(range[2]), wav.length - 1);
    return route.fulfill({
      status: 206,
      contentType: "audio/wav",
      headers: {
        "accept-ranges": "bytes",
        "content-range": `bytes ${first}-${last}/${wav.length}`,
      },
      body: wav.subarray(first, last + 1),
    });
  });
}

/** The URL answers with an HTML page instead of audio. */
export async function installHtmlHost(page: Page) {
  await page.route(`${AUDIO_HOST}/**`, (route) =>
    route.fulfill({ status: 200, contentType: "text/html", body: "<html><body>not audio</body></html>" }),
  );
}

/** The URL answers 404. */
export async function installNotFoundHost(page: Page) {
  await page.route(`${AUDIO_HOST}/**`, (route) => route.fulfill({ status: 404, body: "" }));
}

/** The connection is aborted. */
export async function installAbortedHost(page: Page) {
  await page.route(`${AUDIO_HOST}/**`, (route) => route.abort());
}
