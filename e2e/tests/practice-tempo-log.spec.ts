import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, practiceItems, seedPlan, signInFresh, tempoEntries } from "../support/practice";

// US3: log the current tempo, review the exercise's entries, delete mistakes, summary lines.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [
    { day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 80, target_bpm: 120 },
    { day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 60, target_bpm: 90 },
  ]);
});

async function logAt(page: import("@playwright/test").Page, press: string[]) {
  for (const key of press) await page.locator(key).click();
  await page.locator("#tempo-log-add").click();
  await page.clock.runFor(1100);
}

test("logs 80/85/90, deletes 85, and keeps them across a reload", async ({ page }) => {
  await openPractice(page);
  await logAt(page, []);
  await logAt(page, ["#metronome-step-p5"]);
  await logAt(page, ["#metronome-step-p5"]);
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(3);
  await expect(page.locator("#tempo-log-list > li").nth(0)).toContainText("80");
  await expect(page.locator("#tempo-log-list > li").nth(2)).toContainText("90");

  await page.locator("#tempo-log-list > li").nth(1).locator("button").click();
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(2);

  await expect.poll(async () => (await tempoEntries(page)).filter(e => !e.deleted).map(e => e.bpm).sort()).toEqual([80, 90]);
  await page.reload();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(2);
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "90");
});

test("an entry shows once on the server and in the other block's own exercise only", async ({ page }) => {
  await openPractice(page);
  await logAt(page, []);
  await expect.poll(async () => (await tempoEntries(page)).length).toBe(1);
  await practiceItems(page).nth(1).click();
  await expect(page.locator("#tempo-log-list")).toHaveCount(0);
  await expect(page.locator("#tempo-log-empty")).toBeVisible();
  expect(await tempoEntries(page)).toHaveLength(1);
});

test("the summary lists the day's tempos", async ({ page }) => {
  await openPractice(page);
  await logAt(page, []);
  await page.locator("#practice-complete").click();
  await practiceItems(page).nth(1).click();
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect(page.locator("#practice-summary-tempos-count")).toBeVisible();
  await expect(page.locator("#practice-summary-tempos-list li")).toHaveCount(1);
});
