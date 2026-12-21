import { test, expect } from "@playwright/test";
import { metronomeProbe, openPractice, seedPlan, setVisibility, signInFresh } from "../support/practice";
import { practiceTab } from "../support/tablature";

// @timing — SC-001, SC-003: click intervals and indicator alignment on the real audio clock.
// 60 s by default; TIMING_LONG=1 runs the 10 minutes of the manual measurement.

const RUN_MS = process.env.TIMING_LONG ? 10 * 60_000 : 60_000;

test.use({ timezoneId: "UTC" });
test.setTimeout(RUN_MS + 120_000);

test("@timing 120 bpm keeps its intervals while part of the run is hidden", async ({ browser, page }) => {
  await signInFresh(page);
  const weekday = ((new Date().getUTCDay() + 6) % 7) + 1;
  await seedPlan(page, [{ day: weekday, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 120, target_bpm: 140 }]);
  await openPractice(page);

  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-sound", "running");

  // The beat mark paints in one frame: no transition and no transform.
  const mark = await page.locator(".metronome-mark").first().evaluate(node => {
    const style = getComputedStyle(node);
    return { duration: style.transitionDuration, transform: style.transform };
  });
  expect(mark.duration.split(",").every(value => value.trim() === "0s")).toBe(true);
  expect(mark.transform).toBe("none");

  // A second page in front hides this one for the middle third of the run.
  const front = await page.context().newPage();
  await page.waitForTimeout(RUN_MS / 3);
  await front.goto("about:blank");
  await front.bringToFront();
  await setVisibility(page, "hidden");
  await page.waitForTimeout(RUN_MS / 3);
  await page.bringToFront();
  await setVisibility(page, "visible");
  await page.waitForTimeout(RUN_MS / 3);
  void browser;

  const { clicks, paints, late: probeLate } = await metronomeProbe(page);
  expect(clicks.length).toBeGreaterThan((RUN_MS / 1000) * 2 - 6);
  const sorted = [...clicks].sort((a, b) => a - b);
  let worst = 0;
  for (let i = 1; i < sorted.length; i++) worst = Math.max(worst, Math.abs(sorted[i] - sorted[i - 1] - 500));
  expect(worst, `max |interval − 500 ms| = ${worst.toFixed(2)} ms`).toBeLessThanOrEqual(5);

  // Painted beats come within one frame (17 ms) of the moment their click is heard (p95: a single
  // dropped frame on a loaded host must not fail the run).
  expect(paints.length).toBeGreaterThan(0);
  const byLateness = [...probeLate].sort((a, b) => a - b);
  const late = byLateness[Math.min(byLateness.length - 1, Math.ceil(byLateness.length * 0.95) - 1)];
  expect(late, `p95 indicator − click = ${late.toFixed(2)} ms`).toBeLessThanOrEqual(17);
});

// 049, Principle III: a switch to a variation with a tempo hint keeps the metronome running and
// the click grid stays within 5 ms of the tempo, with no drift of one click.
test("@timing switching variation while running keeps the interval within 5 ms", async ({ page }) => {
  await signInFresh(page);
  const weekday = ((new Date().getUTCDay() + 6) % 7) + 1;
  await seedPlan(page, [
    {
      day: weekday,
      count: 1,
      duration_minutes: 5,
      tools: ["metronome"],
      start_bpm: 120,
      target_bpm: 140,
      tablatures: [
        { label: "Position 5", notes: [[1, 5, 7, null]] },
        { label: "Legato", tempo_hint: 100, notes: [[2, 1, 3, "h"]] },
      ],
    },
  ]);
  await openPractice(page);

  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-sound", "running");
  await page.waitForTimeout(RUN_MS / 3);

  await practiceTab(page, 1).click();
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "100");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  const switchedAt = await page.evaluate(() => performance.now());
  await page.waitForTimeout((RUN_MS * 2) / 3);

  const { clicks } = await metronomeProbe(page);
  // Clicks are timestamped on the page's performance clock; skip the two around the switch.
  const after = [...clicks].filter(time => time > switchedAt + 1500).sort((a, b) => a - b);
  expect(after.length).toBeGreaterThan(10);
  let worst = 0;
  for (let i = 1; i < after.length; i++) worst = Math.max(worst, Math.abs(after[i] - after[i - 1] - 600));
  expect(worst, `max |interval − 600 ms| = ${worst.toFixed(2)} ms`).toBeLessThanOrEqual(5);
  const drift = after[after.length - 1] - after[0] - (after.length - 1) * 600;
  expect(Math.abs(drift), `drift ${drift.toFixed(2)} ms`).toBeLessThan(600);
});

// 052, Principle III: a speed-trainer run (200→240, +20 every bar, 2/4) keeps every interval within
// 5 ms of its step's tempo around each change, with the tab hidden for part of the run, and neither
// adds nor drops a click.
test("@timing speed trainer keeps each step's interval within 5 ms while the tab is hidden", async ({ page }) => {
  test.setTimeout(120_000);
  await signInFresh(page);
  const weekday = ((new Date().getUTCDay() + 6) % 7) + 1;
  await seedPlan(page, [{ day: weekday, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 60, target_bpm: 80 }]);
  await openPractice(page);

  await page.locator("#metronome-signature-2-4").check();
  await page.locator("#metronome-mode-trainer").check();
  await page.locator("#metronome-trainer-start").fill("200");
  await page.locator("#metronome-trainer-target").fill("240");
  await page.locator("#metronome-trainer-increment").fill("20");
  await page.locator("#metronome-trainer-bars").fill("1");
  await page.locator("#metronome-trainer-hold").check();
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-sound", "running");

  // Steps of one 2/4 bar: 2 clicks at 200, 2 at 220, 2 at 240, then 240 until the end. Hide the
  // tab for the second part of the hold so the scheduler's look-ahead alone carries the clicks.
  const front = await page.context().newPage();
  await page.waitForTimeout(3_000);
  await front.goto("about:blank");
  await front.bringToFront();
  await setVisibility(page, "hidden");
  await page.waitForTimeout(12_000);
  await page.bringToFront();
  await setVisibility(page, "visible");
  await page.waitForTimeout(3_000);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "holding");

  const { clicks } = await metronomeProbe(page);
  const sorted = [...clicks].sort((a, b) => a - b);
  // 18 s at 240 bpm after a 1.7 s climb: well over the six clicks of the climb itself.
  expect(sorted.length).toBeGreaterThan(60);

  // The interval after click i is the beat length of the tempo click i is played at.
  const tempoOfClick = (index: number) => (index < 2 ? 200 : index < 4 ? 220 : 240);
  let worst = 0;
  for (let i = 0; i < sorted.length - 1; i++) {
    const error = Math.abs(sorted[i + 1] - sorted[i] - 60_000 / tempoOfClick(i));
    worst = Math.max(worst, error);
    expect(error, `interval after click ${i}`).toBeLessThanOrEqual(5);
  }
  expect(worst).toBeLessThanOrEqual(5);

  // No extra and no missing click: the whole run is on the 240 bpm grid after the climb.
  const span = sorted[sorted.length - 1] - sorted[4];
  const expected = (sorted.length - 5) * (60_000 / 240);
  expect(Math.abs(span - expected), `drift ${(span - expected).toFixed(2)} ms`).toBeLessThan(60_000 / 240);
});
