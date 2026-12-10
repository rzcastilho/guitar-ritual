import { test, expect } from "@playwright/test";
import { createExercise, openPlan, seedPlan, signInFresh } from "../support/plans";

// US1: the library beside the week (quickstart § 2, contracts/ui-plan-screen.md § 5).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("search and category filter the library like the Exercises screen", async ({ page }) => {
  await createExercise(page, { name: "Escalas maiores", category: "technique" });
  await createExercise(page, { name: "Acordes abertos", category: "theory" });
  await seedPlan(page);
  await openPlan(page);

  await expect(page.locator("#library-items li")).toHaveCount(2);

  await page.locator("#library-q").fill("escal");
  await expect(page.locator("#library-items li")).toHaveCount(1);
  await expect(page.locator("#library-items")).toContainText("Escalas maiores");

  await page.locator("#library-q").fill("");
  await page.locator("#library-category-theory").click();
  await expect(page.locator("#library-category-theory")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#library-items li")).toHaveCount(1);
  await expect(page.locator("#library-items")).toContainText("Acordes abertos");
});

test("no match shows a way back, and the library stays usable", async ({ page }) => {
  await createExercise(page, { name: "Escalas maiores" });
  await seedPlan(page);
  await openPlan(page);

  await page.locator("#library-q").fill("zzzz");
  await expect(page.locator("#library-no-results")).toBeVisible();
  await expect(page.locator("#library-items li")).toHaveCount(0);

  await page.locator("#library-clear-filters").click();
  await expect(page.locator("#library-no-results")).toHaveCount(0);
  await expect(page.locator("#library-items li")).toHaveCount(1);
});

test("items are named after the exercise and the selected day", async ({ page }) => {
  await createExercise(page, { name: "Escalas maiores" });
  await seedPlan(page);
  await openPlan(page);

  const item = page.locator("#library-items button").first();
  await expect(item).toHaveAttribute("aria-label", /Escalas maiores a .+/);

  await page.locator("#day-5-select").click();
  await expect(item).toHaveAttribute("aria-label", /^Adicionar Escalas maiores a Sexta/);
});

test("a library without exercises invites to create the first", async ({ page }) => {
  await seedPlan(page);
  await openPlan(page);

  await expect(page.locator("#library-empty")).toBeVisible();
  await expect(page.locator("#library-new-exercise")).toHaveAttribute("href", "/exercises/new?from=plan");
});

test("the shortcut creates an exercise and returns to the plan, also when cancelled", async ({ page }) => {
  await seedPlan(page);
  await openPlan(page);

  await page.locator("#library-new-exercise").click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#exercise_name").fill("Do atalho");
  await page.locator("#save-exercise").click();

  await expect(page).toHaveURL(/\/plan$/);
  await expect(page.locator("#library-items")).toContainText("Do atalho");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(0);

  await page.locator("#library-new-exercise").click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/plan$/);
});
