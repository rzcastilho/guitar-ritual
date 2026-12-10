import { test, expect } from "@playwright/test";
import { openPlans, signInFresh } from "../support/plans";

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

  await openPlans(page);
  await expect(page.locator("#plans-list > li")).toHaveCount(50);

  const start = Date.now();
  await page.locator("#plans-new").click();
  await expect(page.locator("#plan-heading")).toBeVisible({ timeout: 2000 });
  expect(Date.now() - start).toBeLessThan(2000 + 500);

  await openPlans(page);
  await expect(page.locator("#plans-list > li")).toHaveCount(51);
  const first = page.locator("#plans-list > li").first();
  const id = ((await first.getAttribute("id")) ?? "").replace("plans-", "");
  await page.locator(`#plans-rename-${id}`).click();
  await page.locator(`#plans-rename-form-${id} input[name='plan[name]']`).fill("Renamed");
  const renameStart = Date.now();
  await page.locator(`#plans-rename-form-${id} button[type='submit']`).click();
  await expect(page.locator(`#plans-name-${id}`)).toHaveText("Renamed", { timeout: 2000 });
  expect(Date.now() - renameStart).toBeLessThan(2000 + 500);
});
