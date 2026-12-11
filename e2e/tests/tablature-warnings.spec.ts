import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { cell, openNewWithStaff, selectCell, storedTablature } from "../support/tablature";

// US3: signature and tuning with safe warnings (quickstart § 3 step 5).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

async function writeNote(page: import("@playwright/test").Page, string: number, position: number, fret: string) {
  await selectCell(page, string, position);
  await page.keyboard.type(fret);
}

test("4/4 to 3/4 warns with a count, Cancel, Continue, restore and save discards", async ({ page }) => {
  await openNewWithStaff(page);
  await writeNote(page, 3, 14, "5");
  for (let p = 25; p <= 32; p += 1) await writeNote(page, 3, p, "7");

  await page.locator("#tablature-signature-3-4").click();
  const dialog = page.locator("#tablature-signature-dialog");
  await expect(dialog).toBeVisible();
  await expect(page.locator("#tablature-signature-dialog-body")).toContainText("8");

  await page.locator("#tablature-signature-cancel").click();
  await expect(dialog).toBeHidden();
  await expect(page.locator("#tablature-signature-4-4")).toHaveAttribute("aria-pressed", "true");
  expect((await storedTablature(page)).notes).toHaveLength(9);

  await page.locator("#tablature-signature-3-4").click();
  await page.locator("#tablature-signature-continue").click();
  await expect(page.locator("#tablature-signature-3-4")).toHaveAttribute("aria-pressed", "true");
  await expect(cell(page, 3, 14)).toHaveText("5");
  await expect(cell(page, 3, 14)).toHaveAttribute("aria-label", /(measure|compasso) 2, (position|posição) 2/i);
  expect((await storedTablature(page)).notes).toHaveLength(1);

  await page.locator("#tablature-signature-4-4").click();
  await expect(dialog).toBeHidden();
  expect((await storedTablature(page)).notes).toHaveLength(9);

  await page.locator("#tablature-signature-3-4").click();
  await page.locator("#tablature-signature-continue").click();
  await page.locator("#exercise_name").fill("Three four");
  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
  await expect(page.locator("#tablature-signature-3-4")).toHaveAttribute("aria-pressed", "true");
  await page.locator("#tablature-signature-4-4").click();
  expect((await storedTablature(page)).notes).toHaveLength(1);
});

test("Drop D warns, keeps frets and renames the bottom string", async ({ page }) => {
  await openNewWithStaff(page);
  await writeNote(page, 6, 1, "3");

  await page.locator("#tablature-tuning-drop_d").click();
  await expect(page.locator("#tablature-tuning-dialog")).toBeVisible();
  await page.locator("#tablature-tuning-continue").click();

  await expect(cell(page, 6, 1)).toHaveText("3");
  await expect(cell(page, 6, 1)).toHaveAttribute("aria-label", /\bD\b/);
  await expect(page.locator("#tablature-meta")).toContainText("Drop D");
  await expect(page.locator("#exercise_tuning")).toHaveValue("drop_d");
});

test("no warning without notes", async ({ page }) => {
  await openNewWithStaff(page);
  await page.locator("#tablature-signature-3-4").click();
  await page.locator("#tablature-tuning-drop_d").click();
  await expect(page.locator("#tablature-signature-dialog")).toBeHidden();
  await expect(page.locator("#tablature-tuning-dialog")).toBeHidden();
  await expect(page.locator("#tablature-signature-3-4")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#tablature-tuning-drop_d")).toHaveAttribute("aria-pressed", "true");
});
