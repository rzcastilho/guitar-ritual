import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { fillExercise, signInFresh } from "../support/exercises";
import { TUESDAY_NOON, openPractice, seedPlan } from "../support/practice";
import { cell, expectTablatureControlsLargeEnough, openNewWithStaff, storedTablature } from "../support/tablature";

// US5: everything is operable and announced without a pointer (quickstart § 3 step 9, SC-001, SC-006).

const VIEWPORTS = [
  { name: "320 px", width: 320, height: 800 },
  { name: "1440 px", width: 1440, height: 900 },
];

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

test.describe("keyboard-only editing", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
  });

  test("tab into the staff, move, type, erase and operate every control", async ({ page }) => {
    await openNewWithStaff(page);
    await fillExercise(page, { name: "Keyboard" });
    const status = page.locator("#tablature-status");
    await expect(status).toHaveAttribute("role", "status");

    // Roving tabindex: exactly one cell is a tab stop.
    await expect(page.locator("#tablature-staff .tab-cell[tabindex='0']")).toHaveCount(1);
    await cell(page, 1, 1).focus();
    await expect(cell(page, 1, 1)).toBeFocused();
    await expect(status).toContainText(/position 1|posição 1/);

    await page.keyboard.press("ArrowDown");
    await expect(cell(page, 2, 1)).toBeFocused();
    await expect(cell(page, 2, 1)).toHaveAttribute("tabindex", "0");
    await expect(cell(page, 1, 1)).toHaveAttribute("tabindex", "-1");
    await page.keyboard.type("5");
    await expect(cell(page, 2, 1)).toBeFocused();
    await expect(cell(page, 2, 1)).toHaveText("5");
    await page.keyboard.press("Backspace");
    await expect(cell(page, 2, 1)).toHaveText("");

    // Technique and muted note from the keyboard.
    await page.keyboard.type("7");
    await page.locator("#tablature-technique-h").focus();
    await page.keyboard.press("Enter");
    await expect(cell(page, 2, 1)).toHaveText("7h");
    await page.locator("#tablature-muted").focus();
    await page.keyboard.press("Space");
    await expect(cell(page, 2, 1)).toHaveText("x");

    // Signature, tuning and measure actions are named buttons reachable by keyboard.
    await page.locator("#tablature-signature-3-4").focus();
    await page.keyboard.press("Enter");
    await expect(page.locator("#tablature-signature-3-4")).toHaveAttribute("aria-pressed", "true");
    await page.locator("#tablature-tuning-drop_d").focus();
    await page.keyboard.press("Enter");
    const dialog = page.locator("#tablature-tuning-dialog");
    if (await dialog.isVisible()) await page.locator("#tablature-tuning-continue").press("Enter");
    await expect(page.locator("#tablature-tuning-drop_d")).toHaveAttribute("aria-pressed", "true");
    await page.locator("#tablature-add-measure").focus();
    await page.keyboard.press("Enter");
    expect((await storedTablature(page)).measures).toBe(3);
    await page.locator("#tablature-remove-measure").focus();
    await page.keyboard.press("Enter");
    expect((await storedTablature(page)).measures).toBe(2);
  });

  test("typing with nothing selected asks to select a position first", async ({ page }) => {
    await openNewWithStaff(page);
    await page.locator("#tablature-digit-5").click();
    await expect(page.locator("#tablature-status")).not.toHaveText("");
    await expect(page.locator("#tablature-hint")).toBeVisible();
  });

  test("eight notes are written by keyboard in under two minutes (SC-001)", async ({ page }) => {
    await openNewWithStaff(page);
    const started = Date.now();
    await cell(page, 1, 1).focus();
    for (let i = 0; i < 8; i++) {
      await page.keyboard.type(String(i + 1));
      await page.keyboard.press("ArrowRight");
    }
    expect((await storedTablature(page)).notes).toHaveLength(8);
    expect(Date.now() - started).toBeLessThan(120_000);
  });
});

for (const viewport of VIEWPORTS) {
  test.describe(`axe at ${viewport.name}`, () => {
    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width: viewport.width, height: viewport.height });
    });

    test("editor", async ({ page }) => {
      await signInFresh(page);
      await openNewWithStaff(page);
      await cell(page, 3, 2).click();
      await page.keyboard.type("12");
      await expectNoViolations(page);
      await expectTablatureControlsLargeEnough(page);
    });

    test("practice", async ({ page }) => {
      await page.clock.install({ time: TUESDAY_NOON });
      await signInFresh(page);
      await seedPlan(page, [
        {
          day: 2,
          count: 1,
          duration_minutes: 10,
          tablature: { signature: "4/4", measures: 2, tuning: "standard", notes: [[1, 1, 5, null]] },
        },
      ]);
      await openPractice(page);
      await expect(page.locator("#practice-tablature")).toBeVisible();
      await expectNoViolations(page);
    });
  });
}
