import { test, expect } from "@playwright/test";
import { openPlanBoard } from "../support/plans";
import { TUESDAY, TUESDAY_NOON, openPractice, practiceItems, seedPlan, sessionsOn, signInFresh } from "../support/practice";

// US3-4/5/6: an already finished day opens on the summary; re-completing records only what was redone.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 12, duration_minutes: 5 }]);
});

async function finishDay(page: import("@playwright/test").Page) {
  await openPractice(page);
  for (let i = 0; i < 12; i++) await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect(page.locator("#practice-summary-heading")).toBeFocused();
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
}

test("a finished day opens on the summary; restarting one block records it a second time", async ({ page }) => {
  await finishDay(page);

  await openPractice(page, "summary");
  const summary = page.locator("section#practice-summary.card.card-emphasis");
  await expect(summary).toBeVisible();
  await expect(page.locator("#practice-focus")).toHaveCount(0);
  await expect(page.locator("#practice-tools-column")).toBeHidden();
  await expect(page.locator("#practice-log-slot")).toBeEmpty();
  await practiceItems(page).nth(11).click();
  await expect(page.locator("#practice-summary")).toHaveCount(0);
  await expect(page.locator("#practice-focus")).toBeVisible();
  await page.locator("#practice-restart").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");

  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(2);
  const sessions = await sessionsOn(page, TUESDAY);
  expect(sessions.map((s) => ({ blocks: s.block_count, minutes: s.minutes }))).toEqual([
    { blocks: 12, minutes: 60 },
    { blocks: 1, minutes: 5 },
  ]);
  expect(sessions.reduce((sum, s) => sum + s.minutes, 0)).toBe(65);
});

test("removing a pending block from the plan opens on the summary with one more record", async ({ page }) => {
  await openPractice(page);
  for (let i = 0; i < 11; i++) await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-sync")).toBeHidden();

  // The plan loses its only pending block.
  await openPlanBoard(page);
  await page.locator("#day-2-select").click();
  await page.locator("#day-2 .plan-block button").last().click();
  await page.locator("#block-remove").click();
  await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);
  await openPractice(page, "summary");
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
});
