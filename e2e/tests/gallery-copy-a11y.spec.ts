import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { expectTargetsLargeEnough } from "../support/targets";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// Accessibility of the copy flow: keyboard-only operation, focus return and axe (FR-019, SC-009).
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

const VIEWPORTS = [320, 1920];

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const width of VIEWPORTS) {
  test(`axe and targets on the copy question and the repeat warning at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await page.goto("/gallery/plans/pentatonic-starter");
    await expect(page.locator("#gallery-copy")).toBeVisible();
    await expectNoViolations(page);
    await expectTargetsLargeEnough(page);

    await page.locator("#gallery-copy").click();
    await expect(page.locator("#gallery-copy-question")).toBeVisible();
    await expectNoViolations(page);
    await expectTargetsLargeEnough(page);

    // Not now leaves a copy behind, so the next attempt shows the repeat warning.
    await page.locator("#gallery-copy-not-now").click();
    await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);
    await page.goto("/gallery/plans/pentatonic-starter");
    await page.locator("#gallery-copy").click();
    await expect(page.locator("#gallery-copy-again")).toBeVisible();
    await expectNoViolations(page);
    await expectTargetsLargeEnough(page);
  });
}

test("the copy flow is keyboard-only and focus returns to the Copy button", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/gallery/plans/pentatonic-starter");

  const copy = page.locator("#gallery-copy");
  await copy.focus();
  await expect(copy).toBeFocused();
  await page.keyboard.press("Enter");

  const question = page.locator("#gallery-copy-question");
  await expect(question).toBeVisible();

  // Focus starts inside the modal dialog and the actions are reachable by Tab.
  await expect(page.locator("#gallery-copy-yes, #gallery-copy-not-now").first()).toBeVisible();
  expect(await page.evaluate(() => !!document.activeElement?.closest("dialog"))).toBe(true);
  await expect(page.locator("#gallery-copy-yes")).toBeFocused();
  await page.keyboard.press("Tab");
  await expect(page.locator("#gallery-copy-not-now")).toBeFocused();

  // Esc closes the dialog without the copy being lost, and a repeat attempt returns focus.
  await page.keyboard.press("Escape");
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);

  await page.goto("/gallery/plans/pentatonic-starter");
  await page.locator("#gallery-copy").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#gallery-copy-again")).toBeVisible();

  // Dismissing the repeat warning with the keyboard returns focus to the Copy button.
  await page.keyboard.press("Escape");
  await expect(page.locator("#gallery-copy-again")).toBeHidden();
  await expect(page.locator("#gallery-copy")).toBeFocused();
});
