import { test, expect } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";

// US1: create and save an exercise (quickstart § 4). The list assertions of the same scenarios
// live with the list in exercises-list.spec.ts; here the stored values are read back by
// reopening the saved exercise.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("a name and instructions are enough; defaults are stored", async ({ page }) => {
  await openNewExercise(page);
  await fillExercise(page, { name: "Spider walk", instructions: "Slowly, one fret per finger." });
  await saveExercise(page);

  await expect(page).toHaveURL(/\/exercises\/[0-9a-f-]{36}/);
  await expect(page.locator("#back-to-list")).toBeVisible();

  await page.reload();
  await expect(page.locator("#exercise_name")).toHaveValue("Spider walk");
  await expect(page.locator("#exercise_category_technique")).toBeChecked();
  await expect(page.locator("#exercise_default_duration_minutes")).toHaveValue("15");
  await expect(page.locator("#exercise_default_start_bpm")).toHaveValue("60");
  await expect(page.locator("#exercise_default_target_bpm")).toHaveValue("120");
  await expect(page.locator("#exercise_instructions")).toHaveValue("Slowly, one fret per finger.");
});

test("an empty name is refused next to the field and nothing is saved", async ({ page }) => {
  await openNewExercise(page);
  await fillExercise(page, { name: "   " });
  await page.locator("#save-exercise").click();

  await expect(page.locator("#exercise_name_error")).toBeVisible();
  await expect(page.locator("#exercise_name")).toHaveAttribute("aria-invalid", "true");
  await expect(page.locator("#exercise_name")).toBeFocused();
  await expect(page).toHaveURL(/\/exercises\/new$/);
});

test("the summary follows the form without the network", async ({ page, context }) => {
  await openNewExercise(page);
  await context.setOffline(true);

  await fillExercise(page, { name: "Legato", category: "theory", duration: "30", startBpm: "70", targetBpm: "110" });

  await expect(page.locator("#summary-name")).toHaveText("Legato");
  await expect(page.locator("#summary-category .category-name")).toHaveText(/Teoria|Theory/);
  await expect(page.locator("#summary-duration")).toContainText("30");
  await expect(page.locator("#summary-tempo")).toContainText("70");
  await expect(page.locator("#summary-tempo")).toContainText("110");

  await context.setOffline(false);
});

test("saving again updates the same exercise", async ({ page }) => {
  await openNewExercise(page);
  await fillExercise(page, { name: "First" });
  await saveExercise(page);
  const url = page.url();

  await fillExercise(page, { name: "Second" });
  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();

  expect(page.url()).toBe(url);
  await page.reload();
  await expect(page.locator("#exercise_name")).toHaveValue("Second");
});

test("a duplicate name is saved with a warning", async ({ page }) => {
  await openNewExercise(page);
  await fillExercise(page, { name: "Café Scales" });
  await saveExercise(page);

  await openNewExercise(page);
  await fillExercise(page, { name: "  cafe scales " });
  await saveExercise(page);

  await expect(page.locator("#exercise-status .exercise-warning")).toBeVisible();
});

test("a script-shaped name is shown literally", async ({ page }) => {
  const name = "<img src=x onerror=alert(1)>";
  let dialog = false;
  page.on("dialog", () => (dialog = true));

  await openNewExercise(page);
  await fillExercise(page, { name });
  await saveExercise(page);

  await expect(page.locator("#summary-name")).toHaveText(name);
  await expect(page.locator("#summary-name img")).toHaveCount(0);
  expect(dialog).toBe(false);
});
