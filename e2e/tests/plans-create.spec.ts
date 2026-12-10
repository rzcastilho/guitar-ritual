import { test, expect } from "@playwright/test";
import { openPlan, seedPlan, signInFresh } from "../support/plans";

// US2 #1–#4: create named plans, one-step empty state, rename, name validation.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("#1 a new named plan appears with seven rest days, selected, and the active plan is unchanged", async ({
  page,
}) => {
  const technique = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  await openPlan(page);

  await page.locator("#plan-new").click();
  await expect(page.locator("#plan-new-form input[name='plan[name]']")).toBeFocused();
  await page.locator("#plan-new-form input[name='plan[name]']").fill("Repertoire");
  await page.locator("#plan-new-form button[type='submit']").click();

  await expect(page.locator("#plan-heading")).toHaveText("Repertoire");
  await expect(page.locator("#plan-action-status")).toBeVisible();
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(0);
  for (let day = 1; day <= 7; day++) await expect(page.locator(`#day-${day}`)).toBeVisible();
  await expect(page.locator(`#plan-active-badge-${technique}`)).toBeVisible();
  await expect(page.locator("#plan-active-state")).toContainText("Não ativo");
});

test("#2 the empty state creates the first plan in one step and it is active", async ({ page }) => {
  await openPlan(page);
  await page.locator("#create-plan").click();

  await expect(page.locator("#day-1")).toBeVisible();
  await expect(page.locator("#plan-active-state")).toContainText("Plano ativo");
  await expect(page.locator("#plan-items li")).toHaveCount(1);
});

test("#3 renaming shows the new name in the heading and the list, keeping blocks", async ({ page }) => {
  await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  await openPlan(page);

  await page.locator("#plan-rename").click();
  await expect(page.locator("#plan-rename-form input[name='plan[name]']")).toBeFocused();
  await page.locator("#plan-rename-form input[name='plan[name]']").fill("Scales");
  await page.locator("#plan-rename-form button[type='submit']").click();

  await expect(page.locator("#plan-heading")).toHaveText("Scales");
  await expect(page.locator("#plan-items li", { hasText: "Scales" })).toHaveCount(1);
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(2);
  await expect(page.locator("#plan-rename-form")).toHaveCount(0);
});

test("#4 blank and over-long names are refused inline; Escape closes the form", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  await openPlan(page);

  await page.locator("#plan-new").click();
  const input = page.locator("#plan-new-form input[name='plan[name]']");
  await input.fill("   ");
  await page.locator("#plan-new-form button[type='submit']").click();
  await expect(page.locator("#plan-new-form .field-error")).toBeVisible();

  await input.fill("a".repeat(101));
  await page.locator("#plan-new-form button[type='submit']").click();
  await expect(page.locator("#plan-new-form .field-error")).toBeVisible();
  await expect(page.locator("#plan-items li")).toHaveCount(1);

  await page.keyboard.press("Escape");
  await expect(page.locator("#plan-new-form")).toHaveCount(0);
});
