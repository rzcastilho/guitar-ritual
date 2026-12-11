import { test, expect } from "@playwright/test";
import { createExercise, signInFresh } from "../support/exercises";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// US3: an exercise the user already has is kept; the copied one carries the team mark.
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("an existing exercise with a template's name keeps its name; the copy is marked", async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Cromático 1-2-3-4" });

  await page.goto("/gallery/plans/pentatonic-starter");
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-question")).toBeVisible();
  await page.locator("#gallery-copy-not-now").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);

  await page.goto("/exercises");
  const list = page.locator("#exercises");
  await expect(list).toContainText("Cromático 1-2-3-4 (da equipe)");
  // The user's own exercise keeps its original name.
  // Team templates are global, so a template of that name may be listed too: check the own row.
  await expect(list.locator("li[data-origin=own]").getByText("Cromático 1-2-3-4", { exact: true })).toBeVisible();
  await expect(list.locator("li[data-origin=own] .exercise-row-meta", { hasText: "personalizado a partir de um modelo" }).first()).toBeVisible();
});
