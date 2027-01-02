import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { expectLayoutSound, expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// 070 polish: the plans page, the page after the company's payment page and the Pix stop page at
// 320 to 1920 points, in both languages: the summary is visible beside the confirming button,
// every control is a 44-point target, the whole purchase is reachable with the keyboard, the
// announcements are `role="status"` or `role="alert"` regions and the contrast passes (FR-013).

const WIDTHS = [320, 768, 1440, 1920] as const;
const LANGUAGES = ["en-US", "pt-BR"] as const;

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await post(page, "/__test__/tier", { tier: "free" });
});

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

async function expectSoundPage(page: Page) {
  await expect(page.locator("h1")).toHaveCount(1);
  await expectNoPageHScroll(page);
  await expectLayoutSound(page);
  await expectTargetsLargeEnough(page);
  await expectNoViolations(page);
}

/** The summary and the confirming button are in the viewport at the same time. */
async function expectSummaryBesideButton(page: Page) {
  const button = page.locator("#continue-to-payment");
  await button.scrollIntoViewIfNeeded();
  const viewport = page.viewportSize()!;
  for (const selector of ["#pro-summary", "#continue-to-payment"]) {
    const box = await page.locator(selector).boundingBox();
    expect(box, `${selector} has a box`).not.toBeNull();
    expect(box!.y, `${selector} starts in the viewport`).toBeGreaterThanOrEqual(0);
    expect(box!.y + box!.height, `${selector} ends in the viewport`).toBeLessThanOrEqual(viewport.height);
  }
}

/** Tab reaches the control within a bounded number of presses. */
async function tabTo(page: Page, selector: string) {
  const target = page.locator(selector);
  for (let step = 0; step < 60; step++) {
    if (await target.evaluate((element) => element === document.activeElement)) return;
    await page.keyboard.press("Tab");
  }
  expect(await target.evaluate((element) => element === document.activeElement), `Tab reaches ${selector}`).toBe(true);
}

for (const locale of LANGUAGES) {
  test.describe(locale, () => {
    test.use({ locale });

    for (const width of WIDTHS) {
      test(`the plans page at ${width} px: card and Pix`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });

        await page.goto("/account/pro?plan=yearly&brazil=0");
        await expect(page.locator("#pro-summary")).toBeVisible();
        await expectSoundPage(page);
        await expectSummaryBesideButton(page);

        await page.goto("/account/pro?plan=monthly&brazil=1&method=pix");
        await expect(page.locator("#pro-summary")).toHaveAttribute("data-renews", "false");
        await page.locator("#age-confirmed").check();
        await expect(page.locator("#continue-to-payment")).toBeEnabled();
        await expectSoundPage(page);
        await expectSummaryBesideButton(page);

        // The Pix panel: the code, the remaining time and the copy status are announced in place.
        await page.locator("#continue-to-payment").click();
        await expect(page.locator("#pix-pending")).toBeVisible();
        await expect(page.locator("#pix-copy-status")).toHaveAttribute("role", "status");
        await expectSoundPage(page);
      });

      // Each state on its own account: a paid account is shown its plan, not the offers.
      const startCardPurchase = async (page: Page) => {
        await page.goto("/account/pro?plan=monthly&brazil=0");
        await page.locator("#age-confirmed").check();
        await page.locator("#continue-to-payment").click();
        await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//);
      };

      test(`the return page at ${width} px: confirming`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        // Coming back before the company has said anything.
        await startCardPurchase(page);
        await page.locator("#sim-leave").click();
        const id = new URL(page.url()).searchParams.get("purchase")!;
        await page.goto(`/account/pro/return?purchase=${id}`);
        await expect(page.locator("#payment-confirming")).toHaveAttribute("role", "status");
        await expectSoundPage(page);
      });

      test(`the return page at ${width} px: confirmed`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await startCardPurchase(page);
        await page.locator("#sim-pay").click();
        await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
        await expect(page.locator("#payment-confirmation")).toHaveAttribute("role", "status");
        await expectSoundPage(page);
      });

      test(`the return page at ${width} px: refused`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await startCardPurchase(page);
        await page.locator("#sim-refuse").click();
        await expect(page.locator("#payment-refused")).toBeVisible({ timeout: 60_000 });
        await expect(page.locator("#payment-refused")).toHaveAttribute("role", "alert");
        await expectSoundPage(page);
      });

      test(`the Pix stop pages at ${width} px: confirmation, done and neutral`, async ({ page }) => {
        const response = await page.request.get("/__test__/billing/pix-reminder-link");
        expect(response.status()).toBe(200);
        const { path } = (await response.json()) as { path: string };

        const visitor = await page.context().browser()!.newContext({ locale, viewport: { width, height: 900 } });
        const bare = await visitor.newPage();
        await bare.goto(path);
        await expect(bare.locator("#pro-reminders-off-confirm")).toBeVisible();
        await expectSoundPage(bare);

        await bare.locator("#pro-reminders-off-confirm").click();
        await expect(bare.locator("#pro-reminders-off-done-title")).toBeVisible();
        await expectSoundPage(bare);

        await bare.goto("/pro/reminders/off/garbled");
        await expect(bare.locator("h1")).toBeVisible();
        await expectSoundPage(bare);
        await visitor.close();
      });
    }

    test("the whole purchase is reachable with the keyboard alone", async ({ page }) => {
      await page.setViewportSize({ width: 1440, height: 900 });
      await page.goto("/account/pro?plan=monthly&brazil=0");
      await expect(page.locator(".phx-connected").first()).toBeVisible();

      // The continue button is off until the age box is ticked with the space bar.
      await expect(page.locator("#continue-to-payment")).toBeDisabled();
      await tabTo(page, "#age-confirmed");
      await page.keyboard.press("Space");
      await expect(page.locator("#continue-to-payment")).toBeEnabled();
      await tabTo(page, "#continue-to-payment");
      await page.keyboard.press("Enter");
      await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//);
    });
  });
}
