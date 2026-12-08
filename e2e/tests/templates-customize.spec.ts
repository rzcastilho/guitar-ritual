import { test, expect } from "@playwright/test";
import { saveExercise, signInFresh, fillExercise } from "../support/exercises";
import { loadTemplates, openLibrary, template } from "../support/templates";

// US3: Customize opens a pre-filled, unsaved exercise; saving creates the user's own copy and
// leaves the template as it was.

test("customize, change the duration, save: own copy at 10 min, template untouched", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [template(`cust-${id}`, `Personalizar ${id}`, { default_duration_minutes: 20 })]);

  await signInFresh(page);
  await openLibrary(page);
  await page.locator("#exercises-count").waitFor();
  await page.locator("#exercise-search").fill(id);
  await expect(page.locator("#exercises li", { hasText: id })).toHaveCount(1);
  await page.locator("#exercises li", { hasText: id }).locator("a").first().click();

  await page.locator("#template-customize").click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#exercise_name")).toHaveValue(`Personalizar ${id}`);
  await expect(page.locator("#exercise_default_duration_minutes")).toHaveValue("20");
  await expect(page.locator("#delete-exercise")).toHaveCount(0);

  await fillExercise(page, { duration: "10" });
  await saveExercise(page);
  await expect(page).toHaveURL(/\/exercises\/[0-9a-f-]{36}/);

  await page.locator("#back-to-list").click();
  await page.locator("#exercise-search").fill(id);
  const rows = page.locator("#exercises li", { hasText: id });
  await expect(rows).toHaveCount(2);
  await expect(rows.locator("[data-role=origin-badge][data-origin=own]")).toHaveCount(1);
  await expect(page.locator("#exercises-count")).toContainText(/^\s*2 de \d+/);

  await rows.locator("[data-role=origin-badge][data-origin=template]").locator("xpath=ancestor::li").locator("a").first().click();
  await expect(page.locator("#template-view")).toBeVisible();
  await expect(page.locator("#template-duration")).toContainText("20");
});
