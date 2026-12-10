import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { deletePlanTwice, openPlans, seedPlan, signInFresh } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";

// FR-017: "Meus planos", its armed two-press delete and the Practice no-active state are accessible.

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
    let technique = "";
    let repertoire = "";

    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width: viewport.width, height: viewport.height });
      await signInFresh(page);
      technique = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 10 }], { name: "Technique" });
      repertoire = await seedPlan(page, [], { name: "Repertoire", active: false });
    });

    test("list, header and 44 px targets", async ({ page }) => {
      await openPlans(page);
      await expect(page.locator("#plans-list")).toBeVisible();
      await expect(page.locator("#plans-list > li")).toHaveCount(2);
      if (viewport.width === 320) {
        const overflow = await page.evaluate(
          () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
        );
        expect(overflow).toBeLessThanOrEqual(0);
      }
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);
    });

    test("armed delete, rename form", async ({ page }) => {
      await openPlans(page);
      await page.locator(`#plans-delete-${technique}`).click();
      await expect(page.locator(`#plans-delete-${technique}`)).toHaveAttribute("data-state", "armed");
      await expect(page.locator(`#plans-delete-hint-${technique}`)).not.toBeEmpty();
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);

      await page.keyboard.press("Escape");
      await page.locator(`#plans-rename-${repertoire}`).click();
      await expect(page.locator(`#plans-rename-form-${repertoire}`)).toBeVisible();
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);
    });

    test("Practice no-active state", async ({ page }) => {
      await openPlans(page);
      await deletePlanTwice(page, page.locator(`#plans-delete-${technique}`));
      await expect(page.locator("#plans-no-active-notice")).toBeVisible();

      await page.goto("/practice");
      await expect(page.locator("#practice-no-active-plan")).toBeVisible();
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);
    });
  });
}

test("keyboard only: arm, Escape cancels, press again deletes", async ({ page }) => {
  await signInFresh(page);
  const technique = await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });
  await openPlans(page);

  const del = page.locator(`#plans-delete-${technique}`);
  await del.focus();
  await page.keyboard.press("Enter");
  await expect(del).toHaveAttribute("data-state", "armed");
  await page.keyboard.press("Escape");
  await expect(del).toHaveAttribute("data-state", "idle");
  await expect(page.locator("#plans-list > li")).toHaveCount(2);

  await del.focus();
  await page.keyboard.press("Enter");
  await expect(del).toHaveAttribute("data-state", "armed");
  await page.keyboard.press("Enter");
  await expect(page.locator("#plans-list > li")).toHaveCount(1);
});

test("the armed button is in Portuguese by default and names the plan", async ({ page }) => {
  await signInFresh(page);
  const technique = await seedPlan(page, [], { name: "Technique" });
  await openPlans(page);
  const del = page.locator(`#plans-delete-${technique}`);
  await del.click();
  await expect(del).toHaveAttribute("data-state", "armed");
  await expect(del).toContainText("Confirmar exclusão");
  await expect(page.locator(`#plans-delete-hint-${technique}`)).toContainText("Technique");
});
