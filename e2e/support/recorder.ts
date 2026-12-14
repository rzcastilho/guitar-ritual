import { expect, type Locator, type Page } from "@playwright/test";
import { installFakeMicrophone } from "./microphone";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "./practice";

/** Marks the microphone explanation as seen, so the recorder starts in its ready state (US1). */
export async function skipExplanation(page: Page): Promise<void> {
  await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
}

/** Signs in, seeds one Tuesday block with the recorder tool, and opens Practice. */
export async function openRecorder(
  page: Page,
  options: { explained?: boolean; reject?: string; tools?: string[] } = {},
): Promise<void> {
  if (options.explained ?? true) await skipExplanation(page);
  // The seeded block is on a Tuesday; the clock starts then and keeps running in real time.
  await page.clock.install({ time: TUESDAY_NOON });
  await page.clock.resume();
  await installFakeMicrophone(page, options.reject ? { reject: options.reject } : {});
  await signInFresh(page);
  const tools = options.tools ?? ["recorder"];
  const tempos = tools.includes("metronome") ? { start_bpm: 80, target_bpm: 120 } : {};
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools, ...tempos }]);
  await openPractice(page);
}

/** The shortened take limit, in milliseconds; call before the page loads. */
export async function setRecorderLimit(page: Page, ms: number): Promise<void> {
  await page.addInitScript((value) => {
    (window as unknown as { __fmRecorderLimitMs: number }).__fmRecorderLimitMs = value;
  }, ms);
}

export const recorder = (page: Page): Locator => page.locator("#recorder");

/** Presses "Record" and waits until the recording is running. */
export async function startRecording(page: Page): Promise<void> {
  await page.locator("#recorder-start").click();
  await expect(recorder(page)).toHaveAttribute("data-phase", "recording");
}

/** Presses "Stop" and waits for the review. */
export async function stopRecording(page: Page): Promise<void> {
  await page.locator("#recorder-stop").click();
  await expect(recorder(page)).toHaveAttribute("data-phase", "review");
}

/** Records for about `ms` milliseconds and stops. */
export async function recordFor(page: Page, ms: number): Promise<void> {
  await startRecording(page);
  await page.waitForTimeout(ms);
  await stopRecording(page);
}

/** The rows of the kept recordings, newest first. */
export const recordingRows = (page: Page): Locator => page.locator("#recorder-recordings > li");

/** Makes every write to IndexedDB fail with `QuotaExceededError` until `restoreStorage` runs. */
export async function failStorageWithQuota(page: Page): Promise<void> {
  await page.evaluate(() => {
    const proto = IDBObjectStore.prototype as unknown as { add: (...args: unknown[]) => unknown; __fmAdd?: (...args: unknown[]) => unknown };
    proto.__fmAdd = proto.add;
    proto.add = () => {
      throw new DOMException("quota", "QuotaExceededError");
    };
  });
}

/** Undoes `failStorageWithQuota`. */
export async function restoreStorage(page: Page): Promise<void> {
  await page.evaluate(() => {
    const proto = IDBObjectStore.prototype as unknown as { add: (...args: unknown[]) => unknown; __fmAdd?: (...args: unknown[]) => unknown };
    if (proto.__fmAdd) proto.add = proto.__fmAdd;
  });
}
