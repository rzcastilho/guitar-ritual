import { test, expect } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip, LINK_FORMS } from "../support/clips";

// US3: loop option, remove and the 20-clip limit (quickstart § 3).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewExercise(page);
});

test("loop is off by default and a toggle survives save and reload", async ({ page }) => {
  await fillExercise(page, { name: "Looping" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "First" });
  await addClip(page, { url: LINK_FORMS[0], end: "0:30", name: "Second" });

  const toggles = page.locator(".clip-row input[type=checkbox][name$='[loop]']");
  await expect(toggles.nth(0)).not.toBeChecked();
  await expect(toggles.nth(1)).not.toBeChecked();

  await toggles.nth(0).check();
  await saveExercise(page);
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();

  await expect(toggles.nth(0)).toBeChecked();
  await expect(toggles.nth(1)).not.toBeChecked();
});

test("remove keeps the order of the others and moves focus", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "A" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "B" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "C" });

  await page.locator(".clip-row").nth(1).locator(".clip-remove").click();
  await expect(page.locator(".clip-name")).toHaveText(["A", "C"]);
  await expect(page.locator("#clip-status")).toContainText("B");
  await expect(page.locator(".clip-row").nth(1).locator(".clip-remove")).toBeFocused();

  await page.locator(".clip-row").nth(1).locator(".clip-remove").click();
  await expect(page.locator(".clip-row").first().locator(".clip-remove")).toBeFocused();

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(page.locator("#clips-empty")).toBeVisible();
  await expect(page.locator("#clip_url")).toBeFocused();
});

test("a default number is not reused while it is still shown", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });

  const names = await page.locator(".clip-name").allTextContents();
  expect(new Set(names).size).toBe(names.length);
});

test("the 20-clip limit disables add and removing one re-enables it", async ({ page }) => {
  test.setTimeout(120_000);
  for (let i = 0; i < 20; i++) await addClip(page, { url: LINK_FORMS[0], end: "1:00" });

  await expect(page.locator("#add-clip")).toBeDisabled();
  await expect(page.locator("#clip-limit")).toBeVisible();

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(page.locator("#add-clip")).toBeEnabled();
  await expect(page.locator("#clip-limit")).toHaveCount(0);
});
