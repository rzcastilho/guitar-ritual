import { test, expect } from "@playwright/test";
import { addFromLibrary, createExercise, drawnBlocks, openPlan, signInFresh } from "../support/plans";

// US1: empty state → create the plan → build the week from the library (quickstart § 2).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("create the plan with a double click and add an exercise twice to Wednesday", async ({ page }) => {
  const started = Date.now();
  await createExercise(page, { name: "Escalas maiores", duration: "20" });

  await openPlan(page);
  await expect(page.locator("#plan-empty")).toBeVisible();
  await expect(page.locator("#plan-board")).toHaveCount(0);

  await page.locator("#create-plan").dblclick();
  await expect(page.locator("#plan-board")).toBeVisible();
  await expect(page.locator("#plan-empty")).toHaveCount(0);
  await expect(page.locator("#day-1")).toBeVisible();

  // Seven rest days and the totals at zero.
  await expect(page.locator("#plan-board [data-rest='true']")).toHaveCount(7);
  await expect(page.locator("#week-total")).toContainText("0 min");
  await expect(page.locator("#study-days")).toContainText("0 dia de estudo");
  await expect(drawnBlocks(page)).toHaveCount(0);

  await page.locator("#day-3-select").click();
  await expect(page.locator("#day-3-select")).toHaveAttribute("aria-pressed", "true");

  await addFromLibrary(page, "Escalas maiores");
  await addFromLibrary(page, "Escalas maiores");

  const wednesday = page.locator("#day-3 .plan-block");
  await expect(wednesday).toHaveCount(2);
  await expect(page.locator("#day-3-total")).toHaveText("40 min");
  await expect(page.locator("#week-total")).toContainText("40 min");
  await expect(page.locator("#study-days")).toContainText("1 dia");
  await expect(page.locator("#plan-board [data-rest='true']")).toHaveCount(6);

  // The second block is the selected one; both are stored once the queue empties.
  await expect(wednesday.nth(1).locator("button")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#plan-board [data-pending='true']")).toHaveCount(0);

  await page.reload();
  await expect(page.locator("#day-3 .plan-block")).toHaveCount(2);
  await expect(page.locator("#day-3-total")).toHaveText("40 min");

  // SC-001: from the empty state to a built day in under a minute.
  expect(Date.now() - started).toBeLessThan(60_000);
});

test("the same click twice on create leaves a single plan", async ({ page }) => {
  await openPlan(page);
  await page.locator("#create-plan").dblclick();
  await expect(page.locator("#plan-board")).toBeVisible();

  await page.reload();
  await expect(page.locator("#plan-board")).toBeVisible();
  await expect(page.locator("#plan-empty")).toHaveCount(0);
});
