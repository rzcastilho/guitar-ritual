import { test, expect } from "@playwright/test";
import { saveExercise, signInFresh, fillExercise } from "../support/exercises";
import { customizeTemplate, loadTemplates, openLibrary, template } from "../support/templates";

// US3: Customize opens a pre-filled, unsaved exercise; saving creates the user's own copy and
// leaves the template as it was.

test("customize, change the duration, save: own copy at 10 min, template untouched", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [template(`cust-${id}`, `Personalizar ${id}`, { default_duration_minutes: 20 })]);

  await signInFresh(page);
  await openLibrary(page);
  await page.locator("#exercises-count").waitFor();
  await customizeTemplate(page, id);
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
  await expect(page.locator("#exercises li[data-origin=own]", { hasText: id })).toHaveCount(1);
  await expect(page.locator("#exercises-count")).toContainText(/^\s*2 exercícios: 1 seu, 1 modelo/);
  // The copy is listed under "My exercises"; the template stays and notes the copy (#64).
  await expect(page.locator("#exercises-mine li", { hasText: id }).locator(".exercise-row-meta")).toContainText(
    "personalizado a partir de um modelo",
  );

  // A template row offers only Customize, which opens the editor with a copy (no delete control).
  const templateRow = page.locator("#exercises li[data-origin=template]", { hasText: id });
  await expect(templateRow.locator("a[id^=edit-], button[id^=delete-]")).toHaveCount(0);
  await expect(templateRow.locator(".exercise-row-meta")).toContainText("você tem uma versão sua");
  await templateRow.locator("a[id^=customize-]").click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator("#exercise_default_duration_minutes")).toHaveValue("20");
});
