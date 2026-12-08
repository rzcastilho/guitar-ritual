import { test, expect } from "@playwright/test";
import {
  TUESDAY_NOON,
  openPractice,
  seedPlan,
  setVisibility,
  signInFresh,
  timerSeconds,
} from "../support/practice";

// US1: the timer follows the clock, not the screen; zero shows a choice and a sound status.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }]);
  await openPractice(page);
});

test("3 minutes with the tab hidden are not lost", async ({ page }) => {
  await page.locator("#practice-start").click();
  await page.clock.runFor(60_000);
  await setVisibility(page, "hidden");
  await page.clock.fastForward(180_000);
  await setVisibility(page, "visible");

  const shown = await timerSeconds(page);
  expect(Math.abs(shown - (600 - 240))).toBeLessThanOrEqual(1);
});

test("a 10-minute run drifts at most 1 s", async ({ page }) => {
  await page.locator("#practice-start").click();
  await page.clock.runFor(5 * 60_000);
  expect(Math.abs((await timerSeconds(page)) - 300)).toBeLessThanOrEqual(1);
  await page.clock.runFor(5 * 60_000 - 2_000);
  expect(await timerSeconds(page)).toBeLessThanOrEqual(2);
});

test("at zero the choice, the alert and the sound status appear", async ({ page }) => {
  await page.locator("#practice-start").click();
  await page.clock.runFor(10 * 60_000 + 500);

  await expect(page.locator("#practice-timer")).toHaveText("0:00");
  await expect(page.locator("#practice-zero")).toBeVisible();
  await expect(page.locator("#practice-alert")).toContainText("Tempo esgotado");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-sound", /scheduled|played|blocked/);
  await expect(page.locator("#practice-start")).toHaveAttribute("aria-disabled", "true");

  await page.locator("#practice-zero-restart").click();
  await expect(page.locator("#practice-timer")).toHaveText("10:00");
  await expect(page.locator("#practice-zero")).toHaveCount(0);
});
