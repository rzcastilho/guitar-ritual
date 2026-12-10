import { test, expect } from "@playwright/test";
import { openPlan, signInFresh } from "../support/plans";

// FR-006a: at most 100 plans per user.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("creating a plan is refused at 100 and nothing is created", async ({ page }) => {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/plans/seed-many", {
    form: { _csrf_token: csrf, count: "100", prefix: "Plan" },
  });
  expect(response.status()).toBe(200);

  await openPlan(page);
  await expect(page.locator("#plan-items li")).toHaveCount(100);

  await page.locator("#plan-new").click();
  await page.locator("#plan-new-form input[name='plan[name]']").fill("One too many");
  await page.locator("#plan-new-form button[type='submit']").click();

  await expect(page.locator("#flash-error")).toContainText("100");
  await expect(page.locator("#plan-items li")).toHaveCount(100);
});
