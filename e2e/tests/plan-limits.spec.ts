import { test, expect } from "@playwright/test";
import { openPlanBoard, seedPlan, signInFresh } from "../support/plans";

// US4: a day over four hours is highlighted; a day holds at most 30 blocks (quickstart § 6).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("245 minutes is highlighted with icon and text, 240 is not", async ({ page }) => {
  await seedPlan(page, [
    { day: 2, count: 25, duration_minutes: 10 },
    { day: 4, count: 24, duration_minutes: 10 },
  ]);
  await openPlanBoard(page);

  const over = page.locator("#day-2-total");
  await expect(over).toHaveAttribute("data-over-limit", "true");
  await expect(over).toContainText("mais de 4 h");
  await expect(over.locator(".plan-icon")).toBeVisible();

  const exact = page.locator("#day-4-total");
  await expect(exact).not.toHaveAttribute("data-over-limit", "true");
  await expect(exact).not.toContainText("mais de 4 h");
});

test("a full day refuses add and duplicate, and moving into it is unavailable", async ({ page }) => {
  await seedPlan(page, [
    { day: 2, count: 30, duration_minutes: 5 },
    { day: 3, count: 1, duration_minutes: 5 },
  ]);
  await openPlanBoard(page);
  await expect(page.locator("#day-2 .plan-block")).toHaveCount(30);

  // Add to the full day
  await page.locator("#day-2-select").click();
  await page.locator("#library-items button", { hasText: "Seeded exercise 2" }).first().click();
  await expect(page.locator("#day-2 .plan-block")).toHaveCount(30);
  await expect(page.locator("#plan-alert")).toContainText("30 blocos");

  // Duplicate in the full day
  await page.locator("#day-2 .plan-block button").first().click();
  await page.locator("#block-more").click();
  await page.locator("#block-duplicate").click({ force: true });
  await expect(page.locator("#day-2 .plan-block")).toHaveCount(30);
  await expect(page.locator("#plan-alert")).toContainText("30 blocos");

  // Moving the only block of Wednesday into the full Tuesday is unavailable
  await page.locator("#day-3 .plan-block button").first().click();
  await expect(page.locator("#block-move-prev-day")).toHaveAttribute("aria-disabled", "true");
  await page.locator("#block-move-prev-day").click({ force: true });
  await expect(page.locator("#day-2 .plan-block")).toHaveCount(30);
  await expect(page.locator("#day-3 .plan-block")).toHaveCount(1);
});
