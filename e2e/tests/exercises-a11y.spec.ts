import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { createExercise, fillExercise, openList, openNewExercise, saveExercise, seedExercises, signInFresh } from "../support/exercises";

// Accessibility of the exercise library (ui-screens.md § 5, FR-021).

const VIEWPORTS = [
  { name: "320 px", width: 320, height: 800 },
  { name: "1280 px", width: 1280, height: 900 },
];

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const viewport of VIEWPORTS) {
  test.describe(`axe at ${viewport.name}`, () => {
    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width: viewport.width, height: viewport.height });
      await signInFresh(page);
    });

    test("empty library", async ({ page }) => {
      await openList(page);
      await expect(page.locator("#exercises-empty")).toBeVisible();
      await expectNoViolations(page);
    });

    test("list with items and no results", async ({ page }) => {
      await openList(page);
      await seedExercises(page, 3);
      await openList(page);
      await expect(page.locator("#exercises li").first()).toBeVisible();
      await expectNoViolations(page);

      await page.locator("#exercise-search").fill("zzzz");
      await expect(page.locator("#exercises-no-results")).toBeVisible();
      await expectNoViolations(page);
    });

    test("new editor and field errors", async ({ page }) => {
      await openNewExercise(page);
      await expectNoViolations(page);

      await fillExercise(page, { name: " ", startBpm: "7" });
      await page.locator("#save-exercise").click();
      await expect(page.locator(".field-error").first()).toBeVisible();
      await expectNoViolations(page);
    });

    test("after save with a duplicate warning", async ({ page }) => {
      await createExercise(page, { name: "Same" });
      await openNewExercise(page);
      await fillExercise(page, { name: "same" });
      await saveExercise(page);
      await expect(page.locator(".exercise-warning").first()).toBeVisible();
      await expectNoViolations(page);
    });

    test("unsaved and delete dialogs", async ({ page }) => {
      await createExercise(page, { name: "Spider walk" });
      await page.reload();
      await expect(page.locator(".phx-connected")).toBeVisible();

      await fillExercise(page, { startBpm: "80" });
      await page.locator("#back-to-list").click();
      await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
      await expectNoViolations(page);
      await page.locator("#unsaved-stay").click();
      await expect(page.locator("#unsaved-changes-dialog")).toBeHidden();

      await page.locator("#delete-exercise").click();
      await expect(page.locator("#delete-exercise-dialog")).toBeVisible();
      await expectNoViolations(page);
    });

    test("stale dialog and failed-save state", async ({ page }) => {
      await createExercise(page, { name: "Spider walk" });
      const other = await page.context().newPage();
      await other.setViewportSize({ width: viewport.width, height: viewport.height });
      await other.goto(page.url());
      await expect(other.locator(".phx-connected")).toBeVisible();

      await fillExercise(page, { name: "From A" });
      await saveExercise(page);

      await fillExercise(other, { name: "From B" });
      await other.locator("#save-exercise").click();
      await expect(other.locator("#stale-exercise-dialog")).toBeVisible();
      await expectNoViolations(other);

      // Offline gives the failed-save state without the shared fault-injection seam.
      await fillExercise(page, { name: "From A again" });
      await page.context().setOffline(true);
      await page.locator("#save-exercise").click();
      await expect(page.locator("#exercise-save-indicator [data-state='not-saved']")).toBeVisible();
      await expectNoViolations(page);
      await page.context().setOffline(false);
    });
  });
}

test("keyboard only: create, search, filter, open, edit, save, delete", async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Spider walk" });
  await createExercise(page, { name: "Major scales", category: "theory" });

  await openList(page);
  await page.locator("#exercise-search").focus();
  await page.keyboard.type("scales");
  await expect(page.locator("#exercises .exercise-name")).toHaveText(["Major scales"]);

  // The category filter is a native select: keyboard selection.
  await page.locator("#exercise-category-filter").focus();
  await page.locator("#exercise-category-filter").selectOption("theory");
  await expect(page.locator("#exercises-count")).toContainText("1 de 2");

  await page.locator("#exercises a.exercise-link").first().focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator(".phx-connected")).toBeVisible();

  await page.locator("#exercise_name").focus();
  await page.keyboard.press("End");
  await page.keyboard.type(" II");
  await page.locator("#save-exercise").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
  await expect(page.locator("#exercise_name")).toHaveValue("Major scales II");

  await page.locator("#delete-exercise").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#cancel-delete")).toBeFocused();
  await page.keyboard.press("Tab");
  await expect(page.locator("#confirm-delete")).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  // The search and category filter are kept in the address, so only the other exercise remains.
  await expect(page.locator("#exercises-count")).toContainText("0 de 1");
});
