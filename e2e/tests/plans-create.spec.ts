import { test, expect } from "@playwright/test";
import { openPlan, openPlans, seedPlan, signInFresh } from "../support/plans";

// US2 #1–#4: create plans, one-step empty state, rename in place, name validation.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("#1 a new plan opens with seven rest days and the active plan is unchanged", async ({ page }) => {
  const technique = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  await openPlans(page);

  await page.locator("#plans-new").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);
  await expect(page.locator("#plan-heading")).toBeVisible();
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(0);
  for (let day = 1; day <= 7; day++) await expect(page.locator(`#day-${day}`)).toBeVisible();

  await openPlans(page);
  await expect(page.locator("#plans-list > li")).toHaveCount(2);
  await expect(page.locator(`#plans-active-tag-${technique}`)).toBeVisible();
  await expect(page.locator("[id^='plans-active-tag-']")).toHaveCount(1);
});

test("#2 the empty state creates the first plan in one step and it is active", async ({ page }) => {
  await openPlan(page);
  await page.locator("#create-plan").click();

  await expect(page.locator("#day-1")).toBeVisible();
  await expect(page.locator("#plan-action-status")).toBeVisible();

  await openPlans(page);
  await expect(page.locator("#plans-list > li")).toHaveCount(1);
  await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(1);
});

test("#2b the empty Meus planos state creates a plan from scratch", async ({ page }) => {
  await openPlans(page);
  await expect(page.locator("#plans-empty")).toBeVisible();
  await expect(page.locator("#plans-empty-gallery")).toBeVisible();
  await page.locator("#plans-empty-scratch").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);
  await expect(page.locator("#day-1")).toBeVisible();
});

test("#3 renaming shows the new name in the row and the heading, keeping blocks", async ({ page }) => {
  const technique = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  await openPlans(page);

  await page.locator(`#plans-rename-${technique}`).click();
  const input = page.locator(`#plans-rename-form-${technique} input[name='plan[name]']`);
  await expect(input).toBeFocused();
  await input.fill("Scales");
  await page.locator(`#plans-rename-form-${technique} button[type='submit']`).click();

  await expect(page.locator(`#plans-name-${technique}`)).toHaveText("Scales");
  await expect(page.locator(`#plans-rename-form-${technique}`)).toHaveCount(0);

  await page.locator(`#plans-open-${technique}`).click();
  await expect(page.locator("#plan-heading")).toHaveText("Scales");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(2);
});

test("#4 blank and over-long names are refused inline; Escape closes the form", async ({ page }) => {
  const technique = await seedPlan(page, [], { name: "Technique" });
  await openPlans(page);

  await page.locator(`#plans-rename-${technique}`).click();
  const form = `#plans-rename-form-${technique}`;
  const input = page.locator(`${form} input[name='plan[name]']`);
  await input.fill("   ");
  await page.locator(`${form} button[type='submit']`).click();
  await expect(page.locator(`${form} .field-error`)).toBeVisible();

  await input.fill("a".repeat(101));
  await page.locator(`${form} button[type='submit']`).click();
  await expect(page.locator(`${form} .field-error`)).toBeVisible();
  await expect(page.locator(`#plans-name-${technique}`)).toHaveText("Technique");

  await page.keyboard.press("Escape");
  await expect(page.locator(form)).toHaveCount(0);
});
