import { test, expect } from "@playwright/test";
import { createExercise, openNewExercise, signInFresh } from "../support/exercises";

// US4: two-step delete from the editor (quickstart § 7).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Spider walk" });
  await createExercise(page, { name: "Major scales", category: "theory" });
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();
});

test("cancel keeps the exercise, confirm removes it and lowers the count", async ({ page }) => {
  await page.locator("#delete-exercise").click();
  await expect(page.locator("#delete-exercise-dialog")).toBeVisible();
  await expect(page.locator("#delete-exercise-dialog")).toContainText("Major scales");
  await expect(page.locator("#cancel-delete")).toBeFocused();

  await page.locator("#cancel-delete").click();
  await expect(page.locator("#delete-exercise-dialog")).toBeHidden();
  await expect(page.locator("#exercise_name")).toHaveValue("Major scales");

  await page.locator("#delete-exercise").click();
  await page.locator("#confirm-delete").click();

  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  await expect(page.locator("#exercises-count")).toContainText("1 de 1");
  await expect(page.locator("#exercises .exercise-name")).toHaveText(["Spider walk"]);
  await expect(page.locator("#flash-info")).toBeVisible();
});

test("a new exercise has no Delete button", async ({ page }) => {
  await openNewExercise(page);
  await expect(page.locator("#delete-exercise")).toHaveCount(0);
});

test("keyboard only: Esc cancels and returns focus, Tab reaches confirm", async ({ page }) => {
  await page.locator("#delete-exercise").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#cancel-delete")).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(page.locator("#delete-exercise-dialog")).toBeHidden();
  await expect(page.locator("#delete-exercise")).toBeFocused();

  await page.keyboard.press("Enter");
  await page.keyboard.press("Tab");
  await expect(page.locator("#confirm-delete")).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  await expect(page.locator("#exercises-count")).toContainText("1 de 1");
});
