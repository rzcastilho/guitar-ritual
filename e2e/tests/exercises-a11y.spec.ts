import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { emulateScheme } from "../support/theme";
import { createExercise, fillExercise, openList, openNewExercise, saveExercise, seedExercises, signInFresh } from "../support/exercises";

// Accessibility of the exercise library (ui-screens.md § 5, FR-021).

const VIEWPORTS = [
  { name: "320 px", width: 320, height: 800 },
  { name: "1280 px", width: 1280, height: 900 },
];

async function expectNoViolations(page: Page) {
  // A filter change marks the region busy until the reply lands; axe must see the settled state.
  await expect(page.locator("#exercises-region[aria-busy='true']")).toHaveCount(0);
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

    for (const scheme of ["dark", "light"] as const) {
      test(`list with items and no results (${scheme})`, async ({ page }) => {
        await emulateScheme(page, scheme);
        await openList(page);
        await seedExercises(page, 3);
        await openList(page);
        await expect(page.locator("#exercises li").first()).toBeVisible();
        await expectNoViolations(page);

        await page.locator("#category-chip-theory").click();
        await expect(page.locator("#category-chip-theory")).toHaveAttribute("aria-pressed", "true");
        await expectNoViolations(page);

        await page.locator("#exercise-search").fill("zzzz");
        // The request leaves after the debounce; the busy marking is only over once it was answered.
        await expect(page).toHaveURL(/q=zzzz/);
        await expect(page.locator("#exercises-mine-empty")).toBeVisible();
        await expect(page.locator("#clear-filters")).toBeVisible();
        await expectNoViolations(page);
      });
    }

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
      await expect(page.locator("#delete-exercise")).toHaveAttribute("data-state", "armed");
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
  await expect(page.locator("#exercises .exercise-row-name")).toHaveText(["Major scales"]);

  // The category chips are buttons: keyboard activation.
  await page.locator("#category-chip-theory").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#exercises-count")).toContainText("1 exercício: 1 seu, 0 modelos");
  // The search alone already gives that count: wait for the filter's own update, which re-renders
  // the rows, so the link focused next is not replaced before Enter reaches it.
  const edit = page.locator("#exercises a[id^=edit-]").first();
  await expect(edit).toHaveAttribute("href", /category=theory/);

  await edit.focus();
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
  await expect(page.locator("#delete-exercise")).toHaveAttribute("data-state", "armed");
  await expect(page.locator("#delete-exercise")).toBeFocused();
  await expect(page.locator("#delete-exercise")).toHaveAttribute("data-ready", "true");
  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  // The search and category filter are kept in the address, so only the other exercise remains.
  await expect(page.locator("#exercises-count")).toContainText("0 exercícios: 0 seus, 0 modelos");
});

for (const scheme of ["dark", "light"] as const) {
  test(`every category dot has its name beside it (${scheme})`, async ({ page }) => {
    await signInFresh(page);
    await emulateScheme(page, scheme);
    await createExercise(page, { name: "Spider walk", category: "technique" });
    await createExercise(page, { name: "Major scales", category: "theory" });

    const expectNamed = async () => {
      const dots = await page.locator(".category-marker").count();
      expect(dots).toBeGreaterThan(0);
      const unnamed = await page.evaluate(() =>
        Array.from(document.querySelectorAll(".category-marker"))
          .filter((dot) => {
            // Chips and badges name the category in the next span; a row names it in its meta line.
            const name = dot.nextElementSibling?.classList.contains("category-name")
              ? dot.nextElementSibling
              : dot.closest("li")?.querySelector(".exercise-row-meta");
            return !name || !(name.textContent ?? "").trim() || name.getBoundingClientRect().width === 0;
          })
          .map((dot) => dot.parentElement?.outerHTML.slice(0, 80)),
      );
      expect(unnamed).toEqual([]);
    };

    await openList(page);
    await expectNamed();
    await page.locator("#exercises a[id^=edit-]").first().click();
    await expect(page.locator("#exercise-form")).toBeVisible();
    await expectNamed();
  });
}
