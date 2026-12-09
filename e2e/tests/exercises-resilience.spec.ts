import { test, expect, type Page } from "@playwright/test";
import { armDelete, createExercise, fillExercise, signInFresh } from "../support/exercises";

// US5: failed, stale and deleted-elsewhere saves (quickstart § 8).

async function failNextSave(page: Page) {
  const csrf = await page.locator("meta[name='csrf-token']").getAttribute("content");
  const response = await page.request.post("/__test__/exercises/fail-next-save", {
    form: { _csrf_token: csrf ?? "" },
  });
  expect(response.status()).toBeLessThan(300);
}

async function openSecondTab(page: Page) {
  const other = await page.context().newPage();
  await other.goto(page.url());
  await expect(other.locator(".phx-connected")).toBeVisible();
  return other;
}

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("a failed save keeps the values and a retry succeeds", async ({ page }) => {
  await createExercise(page, { name: "Spider walk" });
  await fillExercise(page, { name: "Spider walk 2", instructions: "Slowly" });
  await failNextSave(page);

  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='not-saved']")).toBeVisible();
  await expect(page.locator("#exercise_name")).toHaveValue("Spider walk 2");
  await expect(page.locator("#exercise_instructions")).toHaveValue("Slowly");

  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
  await expect(page.locator("#exercise-save-indicator [data-state='not-saved']")).toHaveCount(0);
});

test("offline: same message, values survive reconnect", async ({ page, context }) => {
  await createExercise(page, { name: "Spider walk" });
  await fillExercise(page, { name: "Typed offline" });

  await context.setOffline(true);
  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='not-saved']")).toBeVisible();
  await expect(page.locator("#exercise_name")).toHaveValue("Typed offline");

  await context.setOffline(false);
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#exercise_name")).toHaveValue("Typed offline");
  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
});

test("two tabs: stale save offers Reload and Overwrite", async ({ page }) => {
  await createExercise(page, { name: "Spider walk" });
  const other = await openSecondTab(page);

  await fillExercise(page, { name: "From A" });
  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();

  await fillExercise(other, { name: "From B" });
  await other.locator("#save-exercise").click();
  await expect(other.locator("#stale-exercise-dialog")).toBeVisible();
  await other.locator("#stale-reload").click();
  await expect(other.locator("#exercise_name")).toHaveValue("From A");

  await fillExercise(other, { name: "From B" });
  await other.locator("#save-exercise").click();
  await expect(other.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();

  await fillExercise(page, { name: "From A again" });
  await page.locator("#save-exercise").click();
  await expect(page.locator("#stale-exercise-dialog")).toBeVisible();
  await page.locator("#stale-overwrite").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
  await page.reload();
  await expect(page.locator("#exercise_name")).toHaveValue("From A again");
});

test("deleted in one tab, saved in the other: Save as new", async ({ page }) => {
  await createExercise(page, { name: "Spider walk" });
  const other = await openSecondTab(page);

  await armDelete(page, "#delete-exercise");
  await page.locator("#delete-exercise").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);

  await fillExercise(other, { name: "Revived" });
  await other.locator("#save-exercise").click();
  await expect(other.locator("#save-as-new")).toBeVisible();
  await expect(other.locator("#deleted-elsewhere-back")).toBeVisible();

  await other.locator("#save-as-new").click();
  await expect(other.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
  await expect(other.locator("#exercise_name")).toHaveValue("Revived");
});
