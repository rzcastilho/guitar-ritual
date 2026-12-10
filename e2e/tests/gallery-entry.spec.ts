import { test, expect } from "@playwright/test";
import { openPlan, signInFresh } from "../support/plans";

// US4: the empty Plan screen leads to the gallery's team area (quickstart § gallery).

test("no-plan user sees both paths, follows the gallery one and still creates an empty plan", async ({ page }) => {
  await signInFresh(page);
  await openPlan(page);

  await expect(page.locator("#plan-empty")).toBeVisible();
  await expect(page.locator("#plan-empty-gallery")).toHaveAttribute("href", "/gallery#gallery-team");
  await expect(page.locator("#create-plan")).toBeVisible();

  await page.locator("#plan-empty-gallery").click();
  await expect(page).toHaveURL(/\/gallery#gallery-team$/);
  await expect(page.locator("#gallery-team")).toBeVisible();

  await openPlan(page);
  await expect(page.locator("#plan-empty")).toBeVisible();
  await page.locator("#create-plan").click();
  await expect(page.locator(".plan-board")).toBeVisible();
  await expect(page.locator("#plan-empty")).toHaveCount(0);
});
