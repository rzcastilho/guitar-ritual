import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { cell, openNewWithStaff, selectCell, storedTablature } from "../support/tablature";

// US2: techniques and muted notes (quickstart § 3 step 4).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("h appears, toggles off, and slide replaces it", async ({ page }) => {
  await openNewWithStaff(page);
  await selectCell(page, 3, 1);
  await page.keyboard.type("7");

  await page.locator("#tablature-technique-h").click();
  await expect(cell(page, 3, 1)).toHaveText("7h");
  await expect(page.locator("#tablature-technique-h")).toHaveAttribute("aria-pressed", "true");

  await page.locator("#tablature-technique-h").click();
  await expect(cell(page, 3, 1)).toHaveText("7");

  await page.locator("#tablature-technique-h").click();
  await page.locator("#tablature-technique-slide").click();
  await expect(cell(page, 3, 1)).toHaveText("7/");
  expect((await storedTablature(page)).notes).toEqual([[3, 1, 7, "/"]]);
});

test("muted shows x and a second press erases it", async ({ page }) => {
  await openNewWithStaff(page);
  await selectCell(page, 2, 2);

  await page.locator("#tablature-muted").click();
  await expect(cell(page, 2, 2)).toHaveText("x");
  await expect(page.locator("#tablature-muted")).toHaveAttribute("aria-pressed", "true");

  await page.locator("#tablature-muted").click();
  await expect(cell(page, 2, 2)).toHaveText("");
});

test("technique chips are disabled on an empty cell", async ({ page }) => {
  await openNewWithStaff(page);
  await selectCell(page, 4, 4);
  for (const id of ["h", "p", "slide", "b", "vibrato"]) {
    await expect(page.locator(`#tablature-technique-${id}`)).toBeDisabled();
  }
});
