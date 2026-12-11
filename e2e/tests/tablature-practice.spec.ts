import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// US4: the practice Material section shows the saved tablature read-only (quickstart § 3 step 8).

test.use({ timezoneId: "America/Sao_Paulo" });

const TABLATURE = {
  signature: "3/4" as const,
  measures: 2,
  tuning: "drop_d" as const,
  notes: [
    [1, 5, 7, "h"],
    [6, 1, "x", null],
    [3, 12, 12, null],
  ] as [number, number, number | "x", string | null][],
};

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

test("a block with tablature shows the read-only staff with signature, tuning, strings and marks", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tablature: TABLATURE }]);
  await openPractice(page);

  const figure = page.locator("#practice-tablature");
  await expect(page.locator("#practice-material")).toBeVisible();
  await expect(figure).toBeVisible();
  await expect(figure.locator("figcaption")).toContainText("3/4");
  await expect(figure.locator("figcaption")).toContainText("Drop D");
  await expect(figure.locator(".tab-staff")).toHaveAttribute("role", "img");
  await expect(figure.locator(".tab-staff")).toHaveAttribute("aria-label", /3\/4.*Drop D/);
  await expect(figure.locator(".tab-row .tab-string-name")).toHaveText(["e", "B", "G", "D", "A", "D"]);
  await expect(figure.locator(".tab-row[data-string='1'] .tab-cell[data-position='5']")).toHaveText("7h");
  await expect(figure.locator(".tab-row[data-string='6'] .tab-cell[data-position='1']")).toHaveText("x");
  // No clips on this block: no picker or player.
  await expect(page.locator("#practice-clips")).toBeHidden();
  await expect(page.locator("#practice-player")).toBeHidden();
});

test("nothing in the staff is selectable or focusable", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tablature: TABLATURE }]);
  await openPractice(page);

  const figure = page.locator("#practice-tablature");
  await expect(figure).toBeVisible();
  await expect(figure.locator("button, [tabindex]:not(.tab-well), [aria-pressed]")).toHaveCount(0);
  await figure.locator(".tab-cell[data-position='5']").first().click();
  await expect(figure.locator("[aria-pressed]")).toHaveCount(0);
});

test("the staff stays visible when the connection is cut", async ({ page, context }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tablature: TABLATURE }]);
  await openPractice(page);
  await expect(page.locator("#practice-tablature")).toBeVisible();

  await context.setOffline(true);
  await expect(page.locator("#practice-tablature")).toBeVisible();
  await expect(page.locator("#practice-tablature .tab-cell[data-position='5']").first()).toBeVisible();
  await context.setOffline(false);
});

test("a block without notes shows no tablature", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10 }]);
  await openPractice(page);

  await expect(page.locator("#practice-tablature")).toHaveCount(0);
  await expect(page.locator("#practice-material")).toBeHidden();
});
