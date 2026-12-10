import { test, expect } from "@playwright/test";
import { openPractice, seedPlan, signInFresh } from "../support/practice";

// Opt-in measurement against the real platform (research R-16, FR-018):
//   REAL_YOUTUBE=1 npm --prefix e2e test -- clip-player-real
// Needs internet access; never part of the default run.

test.skip(!process.env.REAL_YOUTUBE, "set REAL_YOUTUBE=1 to measure against the real platform");
test.setTimeout(30 * 60_000);

const VIDEO_ID = process.env.REAL_YOUTUBE_VIDEO ?? "dQw4w9WgXcQ";
const START = 135;
const END = 165;
const RUNS = 10;
const TOLERANCE = 1;

type Sample = { event: "start" | "loop" | "finish"; position: number; at: number };

const samples = (page: import("@playwright/test").Page) =>
  page.evaluate(() => (window as unknown as { __clipPlayerSamples?: Sample[] }).__clipPlayerSamples ?? []);

for (const rate of [1, 0.5]) {
  test(`start, stop and loop within 1 s at ${rate}x`, async ({ page }) => {
    await signInFresh(page);
    await page.addInitScript(() => localStorage.setItem("clip-player:measure", "1"));
    await seedPlan(page, [
      { day: ((new Date().getDay() + 6) % 7) + 1, count: 1, duration_minutes: 10, clips: [{ video_id: VIDEO_ID, start: START, end: END, name: "Real", loop: true }] },
    ]);
    await openPractice(page);
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready", { timeout: 20_000 });
    if (rate !== 1) await page.locator(`#practice-player-speed-${rate}`).click();

    // Loops: let the clip wrap RUNS times.
    await page.locator("#practice-player-play").click();
    await expect.poll(async () => (await samples(page)).filter((s) => s.event === "loop").length, { timeout: 25 * 60_000 }).toBeGreaterThanOrEqual(RUNS);

    // Stops: turn the loop off and let it finish, RUNS times.
    for (let run = 0; run < RUNS; run++) {
      const before = (await samples(page)).filter((s) => s.event === "finish").length;
      await page.locator("#practice-player-loop").click();
      await expect.poll(async () => (await samples(page)).filter((s) => s.event === "finish").length, { timeout: 120_000 }).toBeGreaterThan(before);
      await page.locator("#practice-player-loop").click();
      await page.locator("#practice-player-play").click();
    }

    const all = await samples(page);
    const starts = all.filter((s) => s.event === "start");
    const loops = all.filter((s) => s.event === "loop");
    const finishes = all.filter((s) => s.event === "finish");
    expect(starts.length).toBeGreaterThanOrEqual(1);
    for (const s of starts) expect(Math.abs(s.position - START)).toBeLessThanOrEqual(TOLERANCE);
    for (const s of loops) expect(Math.abs(s.position - START)).toBeLessThanOrEqual(TOLERANCE);
    for (const s of finishes) expect(Math.abs(s.position - END)).toBeLessThanOrEqual(TOLERANCE);
  });
}
