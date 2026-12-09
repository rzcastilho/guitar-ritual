import { test, expect } from "@playwright/test";
import { addFromLibrary, createExercise, openPlan, seedPlan, selectPlan, signInFresh } from "../support/plans";

// US3 #1–#4: duplicate a plan; the copy is selected, inactive, independent and named "Copy of …".

const COPY = "Cópia de Technique";

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("#1 the copy has the same blocks, is selected, not active, and the rename form is open", async ({
  page,
}) => {
  const technique = await seedPlan(
    page,
    [{ day: 1, count: 2, duration_minutes: 10, tools: ["metronome"], notes: "Watch the wrist" }],
    { name: "Technique" },
  );
  await openPlan(page);

  await page.locator("#plan-duplicate").click();

  await expect(page.locator("#plan-heading")).toHaveText(COPY);
  await expect(page.locator("#plan-rename-form input[name='plan[name]']")).toBeFocused();
  await expect(page.locator("#plan-action-status")).toBeVisible();
  await expect(page.locator("#plan-active-state")).toContainText("Não ativo");
  await expect(page.locator("#day-1 .plan-block")).toHaveCount(2);
  await expect(page.locator(`#plan-active-badge-${technique}`)).toBeVisible();
});

test("#2 edits to the copy leave the original untouched, and the reverse", async ({ page }) => {
  await createExercise(page, { name: "Escalas", duration: "15" });
  await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  await openPlan(page);
  await page.locator("#plan-duplicate").click();
  await expect(page.locator("#plan-heading")).toHaveText(COPY);

  await page.locator("#plan-rename-form input[name='plan[name]']").fill("Variation");
  await page.locator("#plan-rename-form button[type='submit']").click();
  await expect(page.locator("#plan-heading")).toHaveText("Variation");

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
  await openPlan(page);
  await page.locator("#plan-duplicate").click();
  await expect(page.locator("#plan-heading")).toHaveText(COPY);

  await expect(page.locator(`#plan-active-badge-${technique}`)).toBeVisible();
  await expect(page.locator("#plan-items [id^='plan-active-badge-']")).toHaveCount(1);
  await expect(page.locator("#practice-today")).toContainText("Technique");
});

test("#4 the copy of a plan starts without history and is listed once", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  await openPlan(page);
  await page.locator("#plan-duplicate").click();
  await expect(page.locator("#plan-heading")).toHaveText(COPY);

  await expect(page.locator("#plan-items li")).toHaveCount(2);
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(0);
});

test("a 100-character name is shortened so the copy fits the limit", async ({ page }) => {
  const long = "a".repeat(100);
  await seedPlan(page, [], { name: long });
  await openPlan(page);
  await page.locator("#plan-duplicate").click();

  const copy = page.locator("#plan-heading");
  await expect(copy).toContainText("Cópia de aaa");
  const text = (await copy.textContent()) ?? "";
  expect([...text].length).toBeLessThanOrEqual(100);
  await expect(page.locator("#plan-items li")).toHaveCount(2);
});
