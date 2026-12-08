import { test, expect } from "@playwright/test";
import { TUESDAY, TUESDAY_NOON, openPractice, seedPlan, sessionsOn, signInFresh } from "../support/practice";

// US1: practice today's blocks with a timer, finish, get exactly one record.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 5 }]);
});

test("SC-002: two actions from opening Practice to a running timer", async ({ page }) => {
  await openPractice(page);
  await expect(page.locator("#practice-blocks > li")).toHaveCount(3);

  // Action 1 was opening the screen; action 2 is Start.
  await page.locator("#practice-start").click();
  await expect(page.locator("#practice-pause")).toBeVisible();
  await expect(page.locator("#practice-status")).toContainText("Timer iniciado");
});

test("complete one, skip to the third, return to the second: summary and one record", async ({ page }) => {
  await openPractice(page);
  await expect(page.locator("#practice-block-count")).toHaveText("3 blocos");
  await expect(page.locator("#practice-total")).toHaveText("15 min");

  const items = page.locator("#practice-blocks > li button");
  await page.locator("#practice-start").click();
  await page.locator("#practice-pause").click();
  await page.locator("#practice-complete").click();
  await expect(items.nth(0)).toContainText("Concluído");
  await expect(items.nth(1)).toHaveAttribute("aria-pressed", "true");

  await items.nth(2).click();
  await page.locator("#practice-complete").click();
  await expect(items.nth(1)).toHaveAttribute("aria-pressed", "true");
  await page.locator("#practice-complete").click();

  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect(page.locator("#practice-summary-line")).toHaveText("3 blocos · 15 min");
  await expect(page.locator("#practice-summary-heading")).toBeFocused();

  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  const [session] = await sessionsOn(page, TUESDAY);
  expect(session).toMatchObject({ date: TUESDAY, weekday: 2, minutes: 15, block_count: 3 });
});

test("the plan can be reached from the summary", async ({ page }) => {
  await openPractice(page);
  for (let i = 0; i < 3; i++) await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-summary-plan-link")).toHaveAttribute("href", "/plan");
});

test("a user without a plan is sent to build one", async ({ page }) => {
  // A fresh user with no plan row.
  await page.context().clearCookies();
  await signInFresh(page);
  await page.goto("/practice");
  await expect(page.locator("#practice-no-plan")).toBeVisible();
  await expect(page.locator("#practice-no-plan-link")).toHaveAttribute("href", "/plan");
});
