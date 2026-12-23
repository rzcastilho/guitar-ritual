import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import { activatePlan, deactivatePlan, openPlans } from "../support/plans";

// US1 #2 and #6: Practice follows the active plans. SC-007: choosing is one click.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 5 }], { name: "Technique" });
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 20 }], { name: "Repertoire", active: false });
});

test("#2 swapping the active plan makes Practice build its blocks, in one click", async ({ page }) => {
  await openPractice(page);
  await expect(page.locator("#practice-blocks > li")).toHaveCount(3);

  await openPlans(page);
  await activatePlan(page, "Repertoire");
  await deactivatePlan(page, "Technique");

  await openPractice(page);
  await expect(page.locator("#practice-blocks > li")).toHaveCount(1);
  await expect(page.locator("#practice-total")).toHaveText("20 min");
});

test("#6 swapping mid-day shows only the new plan's blocks", async ({ page }) => {
  await openPractice(page);
  await page.locator("#practice-start").click();
  await page.locator("#practice-pause").click();
  await page.locator("#practice-complete").click();

  await openPlans(page);
  await activatePlan(page, "Repertoire");
  await deactivatePlan(page, "Technique");

  await openPractice(page);
  await expect(page.locator("#practice-blocks > li")).toHaveCount(1);
  await expect(page.locator("#practice-blocks > li").first()).not.toContainText("Concluído");
});
