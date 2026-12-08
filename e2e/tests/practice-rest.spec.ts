import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// US3-1/2/3: a rest day offers the other days; the choice survives a reload.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

test("rest day: choose Wednesday, then reload reopens it with a way back to the picker", async ({ page }) => {
  await seedPlan(page, [{ day: 3, count: 2, duration_minutes: 5 }]);
  await openPractice(page, "rest");

  await expect(page.locator("#practice-rest-days button")).toHaveCount(7);
  await expect(page.locator("#practice-rest-day-1")).toHaveAttribute("aria-disabled", "true");
  await page.locator("#practice-rest-day-3").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await expect(page.locator("#practice-practicing")).toHaveText("Blocos de quarta-feira");

  // Starting and pausing saves the day, so the choice is remembered.
  await page.locator("#practice-start").click();
  await page.locator("#practice-pause").click();
  await expect(page.locator("#practice-sync")).toBeHidden();

  await openPractice(page);
  await expect(page.locator("#practice-choose-day")).toBeVisible();
  await expect(page.locator("#practice-practicing")).toHaveText("Blocos de quarta-feira");

  await page.locator("#practice-choose-day").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "rest");
});

test("a plan with no blocks on any day points to the plan", async ({ page }) => {
  await seedPlan(page, []);
  await openPractice(page, "rest");
  await expect(page.locator("#practice-rest-plan-link")).toHaveAttribute("href", "/plan");
  await expect(page.locator("#practice-rest-days button[aria-disabled='true']")).toHaveCount(7);
});

test("without a plan the no-plan state shows", async ({ page }) => {
  await page.goto("/practice");
  await expect(page.locator("#practice-no-plan")).toBeVisible();
  await expect(page.locator("#practice-engine")).toHaveCount(0);
});
