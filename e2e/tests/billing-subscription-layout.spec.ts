import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import AxeBuilder from "@axe-core/playwright";
import { signIn } from "../support/auth";
import { expectLayoutSound, expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// 071 polish: the Subscription screen, a receipt and each panel (cancel, switch, failed renewal)
// at 320 to 1920 points, in both languages: one h1, no page scroll sideways, every control a
// 44-point target and no axe violations. Sales stay open (only `billing-sales-closed` may close
// them); each test runs on a fresh account.

const WIDTHS = [320, 768, 1440, 1920] as const;
const LANGUAGES = ["en-US", "pt-BR"] as const;

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

let email = "";

test.beforeEach(async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  email = `sublayout-${id}@example.com`;
  await signIn(page, { sub: `sublayout-${id}`, email, name: "Layout Tester" });
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await post(page, "/__test__/tier", { tier: "free" });
});

async function subscribe(page: Page) {
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//, { timeout: 20_000 });
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
  await page.goto("/account/subscription");
  await expect(page.locator(".phx-connected")).toBeVisible();
}

async function expectSoundPage(page: Page) {
  await expect(page.locator("h1")).toHaveCount(1);
  await expectNoPageHScroll(page);
  await expectLayoutSound(page);
  await expectTargetsLargeEnough(page);
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const locale of LANGUAGES) {
  test.describe(locale, () => {
    test.use({ locale });

    for (const width of WIDTHS) {
      test(`the screen, its panels and the receipt at ${width} px`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await subscribe(page);

        // The screen itself.
        await expect(page.locator("#subscription-summary")).toBeVisible();
        await expectSoundPage(page);

        // The cancellation panel.
        await page.locator("#cancel-subscription").click();
        await expect(page.locator("#cancel-confirm")).toBeVisible();
        await expectSoundPage(page);
        await page.locator("#keep-subscription").click();
        await expect(page.locator("#cancel-confirm")).toHaveCount(0);

        // The plan switch panel.
        await page.locator("#switch-plan").click();
        await expect(page.locator("#switch-confirm")).toBeVisible();
        await expectSoundPage(page);
        await page.locator("#keep-plan").click();
        await expect(page.locator("#switch-confirm")).toHaveCount(0);

        // The receipt.
        await page.locator("[id^='receipt-link-']").first().click();
        await expect(page.locator("#receipt")).toBeVisible();
        await expectSoundPage(page);
      });

      test(`the failed renewal notice at ${width} px`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await subscribe(page);

        await post(page, "/__test__/billing/renewal-failed", { email });
        await expect(page.locator("#subscription-grace")).toBeVisible({ timeout: 30_000 });
        await expect(page.locator("#subscription-grace")).toHaveAttribute("role", "alert");
        await expectSoundPage(page);
      });
    }
  });
}
