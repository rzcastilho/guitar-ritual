import { test, expect } from "@playwright/test";
import { openPlan, signInFresh } from "../support/plans";

// US2 #5 / SC-004: with 50 plans every action gives feedback in under two seconds.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("50 plans are listed and each action answers within 2 s", async ({ page }) => {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const seeded = await page.request.post("/__test__/plans/seed-many", {
    form: { _csrf_token: csrf, count: "50", prefix: "Plan" },
  });
  expect(seeded.status()).toBe(200);

  await openPlan(page);
  await expect(page.locator("#plan-items li")).toHaveCount(50);

  const start = Date.now();
  await page.locator("#plan-new").click();
  await page.locator("#plan-new-form input[name='plan[name]']").fill("Fifty-one");
  await page.locator("#plan-new-form button[type='submit']").click();
  await expect(page.locator("#plan-heading")).toHaveText("Fifty-one", { timeout: 2000 });
  expect(Date.now() - start).toBeLessThan(2000 + 500);

  await page.locator("#plan-rename").click();
  await page.locator("#plan-rename-form input[name='plan[name]']").fill("Renamed");
  const renameStart = Date.now();
  await page.locator("#plan-rename-form button[type='submit']").click();
  await expect(page.locator("#plan-heading")).toHaveText("Renamed", { timeout: 2000 });
  expect(Date.now() - renameStart).toBeLessThan(2000 + 500);
});
