import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { editPlanBlock, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";

// 038 accessibility of managing a publication: keyboard only, focus on open and back on cancel,
// role="status" for results and role="alert" for refusals, 44-point targets at 320 and 1440, PT and EN.

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const locale of ["en-US", "pt-BR"]) {
  test.describe(locale, () => {
    test.use({ locale });

    for (const width of [320, 1440]) {
      test(`the published plan, withdraw confirmation, update page and list pass axe and target size at ${width} px`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await signInFresh(page);
        const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 15 }], { name: "Accessible" });
        await publishPlan(page, planId, { title: "Accessible plan" });
        await editPlanBlock(page, planId, 1);

        await page.goto(`/plan/${planId}`);
        await expect(page.locator(".phx-connected").first()).toBeVisible();
        await expect(page.locator("#plan-unpublished-changes")).toBeVisible();
        await expectNoViolations(page);
        await expectTargetsLargeEnough(page);

        await page.locator("#plan-withdraw").click();
        await expect(page.locator("#plan-withdraw-panel")).toBeVisible();
        await expectNoViolations(page);
        await expectTargetsLargeEnough(page);

        await page.goto("/plans");
        await expect(page.locator(".phx-connected").first()).toBeVisible();
        await expect(page.locator(`#plans-published-${planId}`)).toBeVisible();
        await expect(page.locator(`#plans-unpublished-${planId}`)).toBeVisible();
        await expectNoViolations(page);
        await expectTargetsLargeEnough(page);

        await page.goto(`/plan/${planId}/publish/update`);
        await expect(page.locator("#publish-form")).toBeVisible();
        await expectNoViolations(page);
        await expectTargetsLargeEnough(page);
        await page.locator("#publish-continue").click();
        await expect(page.locator("#publish-preview")).toBeVisible();
        await expectNoViolations(page);
        await expectTargetsLargeEnough(page);
      });
    }
  });
}

test.describe("keyboard only", () => {
  test.use({ locale: "en-US" });

  test("withdraw is reached, confirmed and cancelled from the keyboard with focus kept in view", async ({ page }) => {
    await signInFresh(page);
    const planId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 15 }]);
    await publishPlan(page, planId, { title: "Keyboard plan" });
    await page.goto(`/plan/${planId}`);
    await expect(page.locator(".phx-connected").first()).toBeVisible();

    const withdraw = page.locator("#plan-withdraw");
    await withdraw.focus();
    await page.keyboard.press("Enter");
    const panel = page.locator("#plan-withdraw-panel");
    await expect(panel).toBeFocused();
    await expect(panel).toHaveAttribute("role", "region");
    await expect(panel).toHaveAttribute("aria-labelledby", "plan-withdraw-heading");

    await page.keyboard.press("Tab");
    await expect(page.locator("#plan-withdraw-cancel")).toBeFocused();
    await page.keyboard.press("Enter");
    await expect(panel).toHaveCount(0);
    await expect(withdraw).toBeFocused();

    await page.keyboard.press("Enter");
    await page.locator("#plan-withdraw-confirm").focus();
    await page.keyboard.press("Enter");
    await expect(page.locator("#plan-action-status")).toHaveAttribute("role", "status");
    await expect(page.locator("#plan-publish")).toBeVisible();
  });

  test("the update page is operable by keyboard and refusals are announced", async ({ page }) => {
    await signInFresh(page);
    const planId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 15 }]);
    await publishPlan(page, planId, { title: "Keyboard update" });
    await page.goto(`/plan/${planId}/publish/update`);
    await expect(page.locator(".phx-connected").first()).toBeVisible();

    await page.locator("#publish-description").fill("");
    await page.locator("#publish-continue").focus();
    await page.keyboard.press("Enter");
    await expect(page.locator("#publish-description")).toHaveAttribute("aria-invalid", "true");

    await page.locator("#publish-description").fill("Updated by keyboard");
    await page.locator("#publish-continue").focus();
    await page.keyboard.press("Enter");
    await expect(page.locator("#publish-preview")).toBeVisible();
    await expect(page.locator("#publish-update-note")).toBeVisible();

    await editPlanBlock(page, planId, 1);
    await page.locator("#publish-confirm").focus();
    await page.keyboard.press("Enter");
    await expect(page.locator("#publish-changed")).toHaveAttribute("role", "status");
  });
});
