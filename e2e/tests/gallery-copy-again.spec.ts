import { test, expect, type Page } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// US4: copying the same plan again warns first; Cancel adds nothing, Copy again adds a second copy.
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

const PLAN = "/gallery/plans/pentatonic-starter";

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function firstCopy(page: Page) {
  await signInFresh(page);
  await page.goto(PLAN);
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-question")).toBeVisible();
  await page.locator("#gallery-copy-not-now").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);
  await page.goto(PLAN);
}

test("a second copy shows the warning; Cancel adds nothing", async ({ page }) => {
  await firstCopy(page);
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-again")).toBeVisible();
  await expect(page.locator("#gallery-copy-question")).toHaveCount(0);

  await page.locator("#gallery-copy-again-cancel").click();
  await expect(page.locator("#gallery-copy-again")).toHaveCount(0);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li")).toHaveCount(1);
});

test("Esc on the warning cancels", async ({ page }) => {
  await firstCopy(page);
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-again")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.locator("#gallery-copy-again")).toHaveCount(0);
  await expect(page.locator("#gallery-copy")).toBeFocused();
});

test("Copy again adds a second, separate copy", async ({ page }) => {
  await firstCopy(page);
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-again")).toBeVisible();
  await page.locator("#gallery-copy-again-confirm").click();
  await expect(page.locator("#gallery-copy-question")).toBeVisible();
  await page.locator("#gallery-copy-not-now").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li")).toHaveCount(2);
});
