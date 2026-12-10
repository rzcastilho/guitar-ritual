import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { openPlan, seedPlan, signInFresh } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";

// FR-017: the plan list, header, delete dialog and Practice no-active state are accessible.

const VIEWPORTS = [
  { name: "320 px", width: 320, height: 800 },
  { name: "1920 px", width: 1920, height: 1080 },
];

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const viewport of VIEWPORTS) {
  test.describe(`plans at ${viewport.name}`, () => {
    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width: viewport.width, height: viewport.height });
      await signInFresh(page);
      await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 10 }], { name: "Technique" });
      await seedPlan(page, [], { name: "Repertoire", active: false });
    });

    test("list, header and 44 px targets", async ({ page }) => {
      await openPlan(page);
      await expect(page.locator("#plan-list")).toBeVisible();
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);
    });

    test("delete dialog", async ({ page }) => {
      await openPlan(page);
      await page.locator("#plan-delete").click();
      await expect(page.locator("#plan-delete-dialog")).toBeVisible();
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);
    });

    test("Practice no-active state", async ({ page }) => {
      await openPlan(page);
      await page.locator("#plan-delete").click();
      await page.locator("#plan-delete-confirm").click();
      await expect(page.locator("#plan-no-active-notice")).toBeVisible();

      await page.goto("/practice");
      await expect(page.locator("#practice-no-active-plan")).toBeVisible();
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);
    });
  });
}

test("keyboard only: delete, cancel returns focus, confirm deletes", async ({ page }) => {
  await signInFresh(page);
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });
  await openPlan(page);

  await page.locator("#plan-delete").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#plan-delete-dialog")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.locator("#plan-delete-dialog")).toBeHidden();
  await expect(page.locator("#plan-delete")).toBeFocused();

  await page.keyboard.press("Enter");
  await page.keyboard.press("Tab");
  await expect(page.locator("#plan-delete-confirm")).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page.locator("#plan-items li")).toHaveCount(1);
});

test("the dialog is in Portuguese by default and names the plan", async ({ page }) => {
  await signInFresh(page);
  await seedPlan(page, [], { name: "Technique" });
  await openPlan(page);
  await page.locator("#plan-delete").click();
  await expect(page.locator("#plan-delete-dialog")).toContainText("Technique");
  await expect(page.locator("#plan-delete-dialog-title")).toHaveText("Excluir este plano?");
});
