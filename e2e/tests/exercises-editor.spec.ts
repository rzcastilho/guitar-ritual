import { test, expect } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh, stepper } from "../support/exercises";
import { expectLayoutSound } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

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

test("the editor has its actions in the header and its fields in section cards", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await openNewExercise(page);

  const header = page.locator("#exercise-editor-header");
  await expect(header.locator("#cancel-exercise.outline-button")).toBeVisible();
  await expect(header.locator("#save-exercise.primary-button")).toHaveAttribute("form", "exercise-form");
  await expect(page.locator("#exercise-form #back-to-list")).toHaveCount(0);
  await expect(page.locator("#exercise-form #save-exercise")).toHaveCount(0);
  await expect(page.locator("#exercise-form .form-actions #exercise-save-indicator")).toHaveCount(1);

  // The back link is the first item of the page header, directly above the title (02 § 6.4).
  await expect(header.locator("#back-to-list.back-link")).toBeVisible();
  const back = await page.locator("#back-to-list").boundingBox();
  const title = await header.locator("h1").boundingBox();
  expect(back!.y + back!.height).toBeLessThanOrEqual(title!.y + 1);
  expect(Math.abs(back!.x - title!.x)).toBeLessThanOrEqual(2);

  await expect(page.locator("section#exercise-info.card #exercise-info-heading")).toBeVisible();
  await expect(page.locator("#exercise-info #exercise_name")).toBeVisible();
  await expect(page.locator("#exercise-info #exercise_instructions")).toBeVisible();
  await expect(page.locator("#exercise-info .stepper")).toHaveCount(3);
  await expect(page.locator("section#clips-section.card")).toBeVisible();
  await expect(page.locator("#exercise-info .field-label").first()).toBeVisible();

  await expect(page.locator("#summary-videos")).toHaveCount(0);
  await expect(page.locator("#exercise-summary #summary-block.plan-block-preview")).toBeVisible();

  await page.locator("#cancel-exercise").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  await expect(page.locator("#exercises-heading")).toBeVisible();
});

test("the steppers share a row at 1440 and stack at 600", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await openNewExercise(page);
  const tops = () =>
    page.locator(".stepper-group .stepper").evaluateAll((els) => els.map((el) => el.getBoundingClientRect().top));
  const wide = await tops();
  expect(wide).toHaveLength(3);
  for (const top of wide) expect(Math.abs(top - wide[0])).toBeLessThanOrEqual(1);

  await page.setViewportSize({ width: 600, height: 900 });
  const lefts = await page.locator(".stepper-group .stepper").evaluateAll((els) => els.map((el) => el.getBoundingClientRect().left));
  const narrow = await tops();
  expect(narrow[1]).toBeGreaterThan(narrow[0]);
  expect(narrow[2]).toBeGreaterThan(narrow[1]);
  expect(Math.abs(lefts[1] - lefts[0])).toBeLessThanOrEqual(1);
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

test("steppers change the values, stop at the limits and feed the summary", async ({ page }) => {
  await openNewExercise(page);
  const duration = stepper(page, "stepper-duration");
  await duration.up(2);
  expect(await duration.value()).toBe(25);
  await expect(page.locator("#summary-duration")).toContainText("25");
  await duration.down(4);
  expect(await duration.value()).toBe(5);
  await expect(duration.decrease).toBeDisabled();

  const start = stepper(page, "stepper-start-bpm");
  await start.up();
  expect(await start.value()).toBe(61);
  await expect(page.locator("#summary-tempo")).toContainText("61");
});

test("Saved stays with a link to the list until the next edit", async ({ page }) => {
  await openNewExercise(page);
  await fillExercise(page, { name: "Spider walk" });
  await saveExercise(page);
  await expect(page.locator("#exercise-saved-view")).toHaveAttribute("href", /\/exercises/);

  await page.waitForTimeout(3500);
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();

  await page.locator("#exercise_name").fill("Spider walk II");
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toHaveCount(0);
});

test("the editor stacks the summary below the form at 390 and 320", async ({ page }) => {
  for (const width of [390, 320]) {
    await page.setViewportSize({ width, height: 800 });
    await openNewExercise(page);
    const form = await page.locator("#exercise-form").boundingBox();
    const summary = await page.locator("#exercise-summary").boundingBox();
    expect(summary!.y).toBeGreaterThanOrEqual(form!.y + form!.height - 1);
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true);
  }
});

test("the editor fits at every width with 44-pt targets", async ({ page }) => {
  for (const width of [320, 390, 1440, 1920]) {
    await page.setViewportSize({ width, height: 900 });
    await openNewExercise(page);
    await expectLayoutSound(page);
    await expectTargetsLargeEnough(page);
  }
});
