import { test, expect } from "@playwright/test";
import { openPlans, signInFresh } from "../support/plans";

// FR-006a: at most 100 plans per user.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("creating or duplicating a plan is refused at 100 and nothing is created", async ({ page }) => {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/plans/seed-many", {
    form: { _csrf_token: csrf, count: "100", prefix: "Plan" },
  });
  expect(response.status()).toBe(200);

  await openPlans(page);
  await expect(page.locator("#plans-list > li")).toHaveCount(100);

  await page.locator("#plans-new").click();
  await expect(page.locator("#plans-limit-notice")).toContainText("100");
  await expect(page).toHaveURL(/\/plans$/);
  await expect(page.locator("#plans-list > li")).toHaveCount(100);

  await page.locator("#plans-list > li").first().locator("button[id^='plans-duplicate-']").click();
  await expect(page.locator("#plans-limit-notice")).toContainText("100");
  await expect(page.locator("#plans-list > li")).toHaveCount(100);
});
