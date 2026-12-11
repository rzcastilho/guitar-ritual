import { test, expect, type Page } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// US1: copy a ready-made plan, answer Yes and land on Practice (SC-001: ≤ 3 actions, < 60 s).
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("open plan, Copy, Yes: the copy is active and Practice opens", async ({ page }) => {
  const started = Date.now();
  await signInFresh(page);
  await page.goto("/gallery/plans/pentatonic-starter");

  // Action 1: Copy. Action 2: Yes. (The plan was opened by the navigation above.)
  await page.locator("#gallery-copy").click();
  const question = page.locator("#gallery-copy-question");
  await expect(question).toBeVisible();
  await expect(question).toContainText("Pentatônica para iniciantes");
  await page.locator("#gallery-copy-yes").click();

  await expect(page).toHaveURL(/\/practice$/);
  expect(Date.now() - started).toBeLessThan(60_000);

  // The plan, with its origin line and the team's exercises, is in the account.
  await page.goto("/plan");
  await expect(page.locator("#plan-heading")).toHaveText("Pentatônica para iniciantes");
  await expect(page.locator("#plan-origin")).toContainText("Pentatônica para iniciantes");

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li[data-active] [id^='plans-name-']")).toHaveText("Pentatônica para iniciantes");

  await page.goto("/exercises");
  await expect(page.locator("#exercises-mine .exercise-row-meta", { hasText: "personalizado a partir de um modelo" }).first()).toBeVisible();
});

// US2: declining leaves the copy inactive and the active plan unchanged.
for (const [label, decline] of [
  ["Not now", (page: Page) => page.locator("#gallery-copy-not-now").click()],
  ["Esc", (page: Page) => page.keyboard.press("Escape")],
] as const) {
  test(`${label}: the copy stays inactive and opens its Plan screen`, async ({ page }) => {
    await signInFresh(page);
    await page.goto("/gallery/plans/pentatonic-starter");
    await page.locator("#gallery-copy").click();
    await expect(page.locator("#gallery-copy-question")).toBeVisible();
    await decline(page);

    await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);
    await expect(page.locator("#plan-heading")).toHaveText("Pentatônica para iniciantes");

    await page.goto("/plans");
    await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(0);
    await expect(page.locator("[id^='plans-activate-']")).toBeVisible();
  });
}
