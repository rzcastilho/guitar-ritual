import { test, expect, type Page } from "@playwright/test";
import { installFakeMicrophone, setMicFrequency } from "../support/microphone";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// FR-018 / SC-007: what Note Reader hears and reads stays on the device. No request, socket frame,
// localStorage write or IndexedDB write carries a reading, a note or the trail; the only item it
// stores is the shared explanation flag.

test.use({ timezoneId: "America/Sao_Paulo", locale: "en-US" });

const FLAG = "fretmonk:tuner:explained";
// A reading in any form it takes on screen: note names, frequency, cents, solfege, the trail.
const READING = /(?<![A-Za-z0-9])(?:E2|A2|A4|D♯3)(?![A-Za-z0-9])|82[.,]4|\b110(?:[.,]0)? ?Hz|\b440(?:[.,]0)? ?Hz|cents?\b|solfege|note-reader-trail|Notes just played/i;

type Writes = { local: { key: string; value: string }[]; idb: string[] };

async function recordStorageWrites(page: Page) {
  await page.addInitScript(() => {
    const writes: Writes = { local: [], idb: [] };
    (window as unknown as { __fmWrites: Writes }).__fmWrites = writes;
    const setItem = Storage.prototype.setItem;
    Storage.prototype.setItem = function (key: string, value: string) {
      if (this === window.localStorage) writes.local.push({ key: String(key), value: String(value) });
      return setItem.call(this, key, value);
    };
    for (const method of ["put", "add"] as const) {
      const original = IDBObjectStore.prototype[method];
      IDBObjectStore.prototype[method] = function (this: IDBObjectStore, value: unknown, key?: IDBValidKey) {
        try {
          writes.idb.push(JSON.stringify([this.name, value, key]));
        } catch {
          writes.idb.push(String(this.name));
        }
        return original.call(this, value, key);
      } as typeof original;
    }
  });
}

const writes = (page: Page) => page.evaluate(() => (window as unknown as { __fmWrites: Writes }).__fmWrites);

test("a session of reading sends and stores nothing about the notes; only the explanation flag is kept", async ({ page }) => {
  await recordStorageWrites(page);
  await installFakeMicrophone(page, { frequency: 82.41 });
  await page.clock.install({ time: TUESDAY_NOON });
  await page.clock.resume();
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["note_reader"] }]);
  await openPractice(page);
  await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "explain");

  const requests: { url: string; method: string; body: string }[] = [];
  const frames: string[] = [];
  page.on("request", (request) => {
    requests.push({ url: request.url(), method: request.method(), body: request.postData() ?? "" });
  });
  page.on("websocket", (socket) => {
    socket.on("framesent", (frame) => frames.push(String(frame.payload)));
  });
  const writesBefore = await writes(page);

  await page.locator("#note-reader-allow").click();
  await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
  const trail = page.locator("#note-reader-trail li");
  await expect(trail).toHaveText(["E2"], { timeout: 4000 });
  await setMicFrequency(page, 110);
  await expect(trail).toHaveText(["E2", "A2"], { timeout: 4000 });
  await setMicFrequency(page, 440);
  await expect(trail).toHaveText(["E2", "A2", "A4"], { timeout: 4000 });
  await expect(page.locator("#note-reader-detail")).toContainText(" Hz · ");
  await page.locator("#note-reader-stop").click();
  await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");

  for (const request of requests) {
    expect(request.url, request.url).not.toMatch(READING);
    expect(request.body, request.url).not.toMatch(READING);
  }
  for (const frame of frames) expect(frame).not.toMatch(READING);

  const after = await writes(page);
  const localWrites = after.local.slice(writesBefore.local.length);
  for (const write of localWrites) {
    expect(write.key, write.key).not.toMatch(READING);
    expect(write.value, `${write.key}=${write.value}`).not.toMatch(READING);
  }
  expect(localWrites.map((w) => w.key).filter((key) => key !== FLAG)).toEqual([]);
  for (const entry of after.idb.slice(writesBefore.idb.length)) expect(entry).not.toMatch(READING);

  expect(await page.evaluate((key) => localStorage.getItem(key), FLAG)).toBe("1");
});
