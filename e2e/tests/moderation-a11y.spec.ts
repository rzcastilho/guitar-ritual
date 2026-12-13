import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signIn } from "../support/auth";
import { deleteAllPlans, editPlanBlock, loadStarterPlans, publishPlan, teamWithdraw } from "../support/gallery";
import { openPlans, seedPlan } from "../support/plans";
import { mintTeamToken } from "../support/templates";
import { expectTargetsLargeEnough } from "../support/targets";

// 040: accessibility of the team-withdrawn notice, the My plans tag and the publish action.
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

const VIEWPORTS = [320, 1440];

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function expectAccessible(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
  await expectTargetsLargeEnough(page);
}

for (const width of VIEWPORTS) {
  test(`axe, keyboard and targets of the team-withdrawn states at ${width} px`, async ({ page, request }) => {
    await page.setViewportSize({ width, height: 900 });
    const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
    await signIn(page, { sub: `mod-a11y-${id}`, email: `mod-a11y-${id}@example.com`, name: "Ana Souza" });
    const token = await mintTeamToken(request, "Ana (a11y)");
    const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: "A11y plan" });
    await publishPlan(page, planId, { title: `A11y ${id}` });
    const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
    await teamWithdraw(request, token, href.split("/gallery/publications/")[1]);

    await page.goto(`/plan/${planId}`);
    await expect(page.locator("#plan-team-withdrawn")).toBeVisible();
    await expect(page.locator("#plan-team-withdrawn")).toHaveAttribute("role", "status");
    await expectAccessible(page);

    await openPlans(page);
    await expect(page.locator(`#plans-team-withdrawn-${planId}`)).toBeVisible();
    await expectAccessible(page);

    await editPlanBlock(page, planId, 1);
    await page.goto(`/plan/${planId}`);
    const publish = page.locator("#plan-publish");
    await expect(publish).toBeVisible();
    await expectAccessible(page);

    // The publish action is reachable and operable by keyboard.
    await publish.focus();
    await expect(publish).toBeFocused();
    await page.keyboard.press("Enter");
    await expect(page.locator("#publish-form")).toBeVisible();
  });
}
