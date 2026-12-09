import { test, expect } from "@playwright/test";
import { metronomeProbe, openPractice, seedPlan, setVisibility, signInFresh } from "../support/practice";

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
