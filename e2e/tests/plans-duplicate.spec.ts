import { test, expect } from "@playwright/test";
import { addFromLibrary, createExercise, openPlans, seedPlan, selectPlan, signInFresh } from "../support/plans";

// US3 #1–#4: duplicate a plan; the copy is inactive, independent and named "Cópia de …".

const COPY = "Cópia de Technique";

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("#1 the copy is listed, not active, and its rename form is open", async ({ page }) => {
  const technique = await seedPlan(
    page,
    [{ day: 1, count: 2, duration_minutes: 10, tools: ["metronome"], notes: "Watch the wrist" }],
    { name: "Technique" },
  );
  await openPlans(page);

  await page.locator(`#plans-duplicate-${technique}`).click();

  await expect(page.locator("#plans-list > li")).toHaveCount(2);
  await expect(page.locator("[id^='plans-rename-form-'][id$='-name']")).toBeFocused();
  await expect(page.locator("#plans-action-status")).toBeVisible();
  await expect(page.locator("[id^='plans-rename-form-'][id$='-name']")).toHaveValue(COPY);
  await expect(page.locator(`#plans-active-tag-${technique}`)).toBeVisible();
  await expect(page.locator("[id^='plans-active-tag-']")).toHaveCount(1);

  await page.keyboard.press("Escape"); // close the rename form so the name shows again
  await selectPlan(page, COPY);
  await expect(page.locator("#day-1 .plan-block")).toHaveCount(2);
});

test("#2 edits to the copy leave the original untouched, and the reverse", async ({ page }) => {
  await createExercise(page, { name: "Escalas", duration: "15" });
  const technique = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  await openPlans(page);
  await page.locator(`#plans-duplicate-${technique}`).click();

  const input = page.locator("[id^='plans-rename-form-'][id$='-name']");
  await input.fill("Variation");
  await page.locator("[id^='plans-rename-form-'] button[type='submit']").click();
  await expect(page.locator("[id^='plans-name-']", { hasText: "Variation" })).toHaveCount(1);

  await selectPlan(page, "Variation");
  await addFromLibrary(page, "Escalas");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(3);
  await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);

  await selectPlan(page, "Technique");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(2);

  await addFromLibrary(page, "Escalas");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(3);
  await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);

  await page.reload();
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(3);
  await selectPlan(page, "Variation");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(3);
});

test("#3 duplicating the active plan keeps it the active plan", async ({ page }) => {
  const technique = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 10 }], { name: "Technique" });
  await openPlans(page);
  await page.locator(`#plans-duplicate-${technique}`).click();
  await expect(page.locator("#plans-list > li")).toHaveCount(2);

  await expect(page.locator(`#plans-active-tag-${technique}`)).toBeVisible();
  await expect(page.locator("[id^='plans-active-tag-']")).toHaveCount(1);

  await page.keyboard.press("Escape"); // close the rename form so the name shows again
  await selectPlan(page, COPY);
  await expect(page.locator("#practice-today")).toContainText("Technique");
});

test("#4 the copy of a plan starts without history and is listed once", async ({ page }) => {
  const technique = await seedPlan(page, [], { name: "Technique" });
  await openPlans(page);
  await page.locator(`#plans-duplicate-${technique}`).click();

  await expect(page.locator("#plans-list > li")).toHaveCount(2);
  await expect(page.locator("[id^='plans-rename-form-'][id$='-name']")).toHaveValue(COPY);
  await page.keyboard.press("Escape"); // close the rename form so the name shows again
  await selectPlan(page, COPY);
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(0);
});

test("a 100-character name is shortened so the copy fits the limit", async ({ page }) => {
  const long = "a".repeat(100);
  const original = await seedPlan(page, [], { name: long });
  await openPlans(page);
  await page.locator(`#plans-duplicate-${original}`).click();

  // The rename form takes the copy's name cell, so the name is the input's value.
  const copy = page.locator("[id^='plans-rename-form-'][id$='-name']");
  await expect(copy).toHaveValue(/^Cópia de aaa/);
  const text = await copy.inputValue();
  expect([...text].length).toBeLessThanOrEqual(100);
  await expect(page.locator("#plans-list > li")).toHaveCount(2);
});
