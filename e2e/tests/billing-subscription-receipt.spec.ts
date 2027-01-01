import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signInFresh } from "../support/exercises";

// 071 US1: the receipt of a payment: its content, owner only, and the print control.

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

test.use({ locale: "en-US" });

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await post(page, "/__test__/tier", { tier: "free" });
});

async function subscribeAndOpenReceipt(page: Page) {
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//, { timeout: 20_000 });
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });

  await page.goto("/account/subscription");
  await page.locator("[id^='receipt-link-']").first().click();
  await expect(page.locator("#receipt")).toBeVisible();
}

test("the receipt shows date, plan, period, amount, method, reference and seller", async ({ page }) => {
  await subscribeAndOpenReceipt(page);

  for (const id of ["date", "plan", "period", "amount", "method", "reference", "seller"]) {
    await expect(page.locator(`#receipt-${id}`)).not.toBeEmpty();
  }
  await expect(page.locator("#receipt-amount")).toHaveText("US$5");
  await expect(page.locator("#receipt-state")).toHaveCount(0);
  await expect(page.locator("#receipt-back")).toHaveAttribute("href", "/account/subscription");
});

test("print calls window.print() and a visitor or another member gets the unknown page", async ({
  page,
  browser,
}) => {
  await subscribeAndOpenReceipt(page);
  const url = page.url();

  await page.evaluate(() => {
    (window as unknown as { __printed: number }).__printed = 0;
    window.print = () => {
      (window as unknown as { __printed: number }).__printed += 1;
    };
  });
  await page.locator("#print-receipt").click();
  expect(await page.evaluate(() => (window as unknown as { __printed: number }).__printed)).toBe(1);

  const other = await browser.newContext({ locale: "en-US", ignoreHTTPSErrors: true });
  const otherPage = await other.newPage();
  await signInFresh(otherPage);
  const response = await otherPage.goto(url);
  expect(response?.status()).toBe(404);
  await expect(otherPage.locator("#receipt")).toHaveCount(0);
  await other.close();
});
