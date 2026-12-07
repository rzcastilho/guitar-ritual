import { test, expect } from "@playwright/test";
import { createExercise, fillExercise, saveExercise, signInFresh } from "../support/exercises";

// US3: leaving the editor with unsaved changes (quickstart § 6).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Spider walk" });
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();
});

test("dirty editor asks before leaving; Stay keeps values, Discard leaves", async ({ page }) => {
  await fillExercise(page, { startBpm: "80" });
  await page.locator("#back-to-list").click();

  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
  await expect(page.locator("#unsaved-stay")).toBeFocused();

  await page.locator("#unsaved-stay").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeHidden();
  await expect(page.locator("#exercise_default_start_bpm")).toHaveValue("80");
  await expect(page).toHaveURL(/\/exercises\/[0-9a-f-]{36}/);

  await page.locator("#back-to-list").click();
  await page.locator("#unsaved-discard").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
});

test("keyboard only: Esc stays, Tab reaches Discard", async ({ page }) => {
  await fillExercise(page, { startBpm: "80" });
  await page.locator("#back-to-list").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#unsaved-stay")).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(page.locator("#unsaved-changes-dialog")).toBeHidden();
  await expect(page.locator("#back-to-list")).toBeFocused();

  await page.keyboard.press("Enter");
  await page.keyboard.press("Tab");
  await expect(page.locator("#unsaved-discard")).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
});

test("closing a dirty editor fires beforeunload", async ({ page }) => {
  await fillExercise(page, { startBpm: "80" });
  await page.locator("#exercise_default_start_bpm").press("End");
  const dialog = page.waitForEvent("dialog");
  await page.close({ runBeforeUnload: true });
  const prompt = await dialog;
  expect(prompt.type()).toBe("beforeunload");
  await prompt.accept();
});

test("clean and just-saved editors leave silently", async ({ page }) => {
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  await expect(page.locator("#unsaved-changes-dialog")).toHaveCount(0);

  await page.goBack();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await fillExercise(page, { startBpm: "80" });
  await saveExercise(page);
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
});
