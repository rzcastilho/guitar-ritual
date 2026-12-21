import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, practiceItems, seedPlan, signInFresh } from "../support/practice";

// US3-7: the tools panel names the block's tools, or points to the plan.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

test("a block with the metronome lists it by name", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"] }]);
  await openPractice(page);
  // With both tempos the metronome area replaces the tools-list line (008).
  await expect(page.locator("#practice-tool-metronome-heading")).toContainText("Metrônomo");
  // One name only: the panel inside the well has no second heading (#122).
  await expect(page.locator("#practice-tool-metronome h3")).toHaveCount(1);
  await expect(page.locator("#practice-tools-plan-link")).toHaveCount(0);
});

test("a block with the metronome shows it in a tool well", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"] }]);
  await openPractice(page);
  await expect(page.locator("#practice-tool-wells #practice-tool-metronome")).toBeVisible();
  await expect(page.locator("#practice-tool-tabs")).toHaveCount(0);
});

test("a block without tools links to the plan", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }]);
  await openPractice(page);
  await expect(page.locator("#practice-tools-plan-link")).toHaveAttribute("href", "/plan");
  await practiceItems(page).nth(1).click();
  await expect(page.locator("#practice-tools-plan-link")).toBeVisible();
});
