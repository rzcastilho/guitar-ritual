import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";
import { failNextCopy, seedCopies } from "../support/plans";

// US5: the copy is all-or-nothing and safe to retry. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

const PLAN = "/gallery/plans/pentatonic-starter";

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("a forced failure adds nothing and the retry works", async ({ page }) => {
  await signInFresh(page);
  await page.goto(PLAN);
  await failNextCopy(page, "blocks");

  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-error")).toBeVisible();
  await expect(page.locator("#gallery-copy-question")).toHaveCount(0);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li")).toHaveCount(0);

  await page.goto(PLAN);
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-question")).toBeVisible();
  await page.locator("#gallery-copy-not-now").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);
});

test("a double click makes one plan", async ({ page }) => {
  await signInFresh(page);
  await page.goto(PLAN);
  await page.locator("#gallery-copy").dblclick();
  await expect(page.locator("#gallery-copy-question")).toBeVisible();
  await page.locator("#gallery-copy-not-now").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li")).toHaveCount(1);
});

test("offline then retry reuses the stored request id and makes one plan", async ({ page }) => {
  await signInFresh(page);
  await page.goto(PLAN);
  await expect(page.locator(".phx-connected")).toBeVisible();

  // The connection drops before the click: the request gets no answer and the id stays stored.
  await page.evaluate(() => (window as any).liveSocket.disconnect());
  await page.locator("#gallery-copy").click();
  const stored = await page.evaluate(() => sessionStorage.getItem("gr:copy:pentatonic-starter"));
  expect(stored).toBeTruthy();

  await page.evaluate(() => (window as any).liveSocket.connect());
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-question")).toBeVisible({ timeout: 15_000 });
  await page.locator("#gallery-copy-not-now").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li")).toHaveCount(1);
});

test("the eleventh copy within an hour is refused and nothing is added", async ({ page }) => {
  await signInFresh(page);
  await page.goto(PLAN);
  await seedCopies(page, 10);

  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-error")).toBeVisible();
  await expect(page.locator("#gallery-copy-question")).toHaveCount(0);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li")).toHaveCount(0);
});
