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

  const toggles = page.locator(".clip-row button[id^='clip-loop-']");
  await expect(toggles.nth(0)).toHaveAttribute("aria-pressed", "false");
  await expect(toggles.nth(1)).toHaveAttribute("aria-pressed", "false");

  await toggles.nth(0).click();
  await expect(toggles.nth(0)).toHaveAttribute("aria-pressed", "true");
  await saveExercise(page);
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();

  await expect(toggles.nth(0)).toHaveAttribute("aria-pressed", "true");
  await expect(toggles.nth(1)).toHaveAttribute("aria-pressed", "false");
});

test("loop leaves the add-clip fields and the form clean of side effects", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "Only" });
  await page.locator(".clip-row button[id^='clip-loop-']").click();
  await expect(page.locator(".clip-row")).toHaveCount(1);
  await expect(page.locator("#clip_url")).toHaveValue("");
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

test("an unnamed clip keeps a visible name after a remove (#70: title or Clip n by place)", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "Kept" });
  await page.locator(".clip-row").first().locator(".clip-remove").click();
  // addClip counts the rows first: wait for the removal so it counts one.
  await expect(page.locator(".clip-row")).toHaveCount(1);
  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });

  const names = (await page.locator(".clip-name").allTextContents()).map(n => n.trim());
  expect(names[0]).toBe("Kept");
  expect(names[1]).not.toBe("");
  expect(names[1]).not.toBe("Kept");
});

test("the 20-clip limit disables add and removing one re-enables it", async ({ page }) => {
  test.setTimeout(120_000);
  for (let i = 0; i < 20; i++) await addClip(page, { url: LINK_FORMS[0], end: "1:00" });

  await expect(page.locator("#add-clip")).toBeDisabled();
  await expect(page.locator("#clips-limit-notice")).toBeVisible();

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(page.locator("#add-clip")).toBeEnabled();
  await expect(page.locator("#clips-limit-notice")).toHaveCount(0);
});
