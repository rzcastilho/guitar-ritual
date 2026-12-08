import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, failNextFact, openPractice, seedPlan, signInFresh, tempoEntries } from "../support/practice";

// US5: two tabs, double taps and interrupted sends never duplicate or lose an entry.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 80, target_bpm: 120 }]);
});

test("two tabs log different entries and one deletes the other's; every entry shows once after reload", async ({ page, context }) => {
  await openPractice(page);
  const second = await context.newPage();
  await second.clock.install({ time: TUESDAY_NOON });
  await openPractice(second);

  await page.locator("#tempo-log-add").click();
  await page.clock.runFor(1100);
  await second.locator("#metronome-step-p5").click();
  await second.locator("#tempo-log-add").click();
  await second.clock.runFor(1100);
  await expect.poll(async () => (await tempoEntries(page)).length).toBe(2);

  await second.reload();
  await expect(second.locator("#tempo-log-list > li")).toHaveCount(2);
  await second.locator("#tempo-log-list > li").nth(0).locator("button").click();
  await expect(second.locator("#tempo-log-list > li")).toHaveCount(1);
  await expect.poll(async () => (await tempoEntries(page)).filter((e) => !e.deleted).length).toBe(1);

  await page.reload();
  await second.reload();
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);
  await expect(second.locator("#tempo-log-list > li")).toHaveCount(1);
});

test("a double tap creates one entry", async ({ page }) => {
  await openPractice(page);
  await page.locator("#tempo-log-add").dblclick();
  await page.clock.runFor(1100);
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);
  await expect.poll(async () => (await tempoEntries(page)).length).toBe(1);
});

test("an interrupted send is retried and creates no duplicate", async ({ page }) => {
  await openPractice(page);
  await failNextFact(page);
  await page.locator("#tempo-log-add").click();
  await page.clock.runFor(1100);
  await page.clock.runFor(5000);
  await expect.poll(async () => (await tempoEntries(page)).length).toBe(1);
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);
});
