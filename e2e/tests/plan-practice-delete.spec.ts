import { test, expect } from "@playwright/test";
import { armDelete } from "../support/exercises";
import { addFromLibrary, createExercise, createPlanBoard, drawnBlocks, expectStoredBlocks, openPlanBoard, signInFresh } from "../support/plans";

// US5: Practice today and the deletion impact (quickstart § US5).

test("Practice today goes to /practice on a rest day", async ({ page }) => {
  await signInFresh(page);
  await createPlanBoard(page);
  await page.locator("#practice-today").click();
  await expect(page).toHaveURL(/\/practice$/);
});

test.describe("deleting an exercise used in the plan", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await createExercise(page, { name: "Spider walk" });
    await createExercise(page, { name: "Major scales", category: "theory" });
    await createPlanBoard(page);
    for (let i = 0; i < 3; i++) await addFromLibrary(page, "Spider walk");
    await addFromLibrary(page, "Major scales");
    await expect(drawnBlocks(page)).toHaveCount(4);
    // The next step leaves the board: every block must be stored first.
    await expectStoredBlocks(page, 4);
  });

  async function openDialog(page: import("@playwright/test").Page) {
    await page.goto("/exercises");
    await page.locator("#exercises li", { hasText: "Spider walk" }).first().locator("a[id^=edit-]").click();
    await expect(page.locator(".phx-connected").first()).toBeVisible();
    await armDelete(page, "#delete-exercise");
  }

  test("cancel keeps the blocks", async ({ page }) => {
    await openDialog(page);
    await expect(page.locator(".delete-impact")).toContainText("usado em 3 blocos");
    await page.locator("#exercise_name").click();
    await expect(page.locator("#delete-exercise")).toHaveAttribute("data-state", "idle");
    await openPlanBoard(page);
    await expect(drawnBlocks(page)).toHaveCount(4);
    // The next step leaves the board: every block must be stored first.
    await expectStoredBlocks(page, 4);
  });

  test("confirm removes exactly those blocks", async ({ page }) => {
    await openDialog(page);
    await expect(page.locator(".delete-impact")).toContainText("usado em 3 blocos");
    await expect(page.locator("#delete-exercise")).toHaveAttribute("data-ready", "true");
    await page.locator("#delete-exercise").click();
    await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
    await openPlanBoard(page);
    await expect(drawnBlocks(page)).toHaveCount(1);
  });
});
