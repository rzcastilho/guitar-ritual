import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deleteAllPlans, seedManyPlans } from "../support/gallery";

// FR-021: with 5,000 plans every search/filter change is visible within 2 s.
test.describe.configure({ mode: "serial" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await seedManyPlans(request, 5000);
});

test.afterEach(async ({ request }) => {
  await deleteAllPlans(request);
});

test("search and filter changes show within 2 s at 5,000 plans", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/gallery");
  await expect(page.locator("#gallery-count")).toContainText("5000");
  await expect(page.locator("#gallery_plans > li")).toHaveCount(20);

  await page.locator("#gallery-q").fill("seeded plan 0042");
  await expect(page.locator("#gallery-count")).toContainText("1 plano", { timeout: 2000 });

  await page.locator("#gallery-q").fill("");
  await page.locator("label:has(#gallery-level-advanced)").click();
  await expect(page).toHaveURL(/level=advanced/, { timeout: 2000 });
  await expect(page.locator("#gallery_plans > li")).toHaveCount(20, { timeout: 2000 });

  await page.locator("label:has(#gallery-topic-rhythm)").click();
  await expect(page).toHaveURL(/topic=rhythm/, { timeout: 2000 });
  await expect(page.locator("#gallery-count")).not.toContainText("5000", { timeout: 2000 });
});
