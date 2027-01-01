import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signInFresh } from "../support/exercises";

// 070 US5: a subscriber sees the current plan, not a second purchase. The simulator stands in for
// the payment company; the sales, confirmation and paid-until test routes (T063) open the shop,
// send the signed confirmations and move the end of the paid period. Each test runs on a fresh
// Free account in English.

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

test.use({ locale: "en-US" });

// Subscribes by card on the company page and waits for the confirmation.
async function subscribe(page: Page, plan: "monthly" | "yearly" = "monthly") {
  await page.goto(`/account/pro?plan=${plan}&brazil=0`);
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//);
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
}

// Buys one Pix month in reais and pays it at once.
async function payPix(page: Page) {
  await page.goto("/account/pro?plan=monthly&brazil=1&method=pix");
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page.locator("#pix-pending")).toBeVisible();
  const id = await page.locator("#pix-pending").getAttribute("data-purchase-id");
  await post(page, "/__test__/payments/confirm", { purchase_id: id as string, kind: "paid" });
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
}

test("a card subscriber sees plan, price and next charge and no purchase control", async ({ page }) => {
  await subscribe(page, "yearly");

  await page.goto("/account/pro");
  await expect(page.locator("#current-plan")).toBeVisible();
  await expect(page.locator("#current-plan")).toHaveAttribute("data-plan", "yearly");
  await expect(page.locator("#current-plan-price")).toHaveText("US$39");
  await expect(page.locator("#current-plan-next-charge")).toBeVisible();
  await expect(page.locator("#current-plan-ends")).toHaveCount(0);
  await expect(page.locator("#continue-to-payment")).toHaveCount(0);
  await expect(page.locator("#pro-form")).toHaveCount(0);
});

test("a Pix buyer mid-period sees the end date and no purchase control", async ({ page }) => {
  await payPix(page);

  await page.goto("/account/pro");
  await expect(page.locator("#current-plan")).toBeVisible();
  await expect(page.locator("#current-plan-ends")).toBeVisible();
  await expect(page.locator("#current-plan-next-charge")).toHaveCount(0);
  await expect(page.locator("#continue-to-payment")).toHaveCount(0);
});

test("a Pix buyer inside the last 7 days is offered the plans again", async ({ page }) => {
  await payPix(page);
  await post(page, "/__test__/billing/paid-until", {
    paid_until: new Date(Date.now() + 3 * 86_400_000).toISOString(),
  });

  await page.goto("/account/pro?plan=monthly&brazil=1&method=pix");
  await expect(page.locator("#current-plan")).toHaveCount(0);
  await expect(page.locator("#continue-to-payment")).toBeVisible();
  await expect(page.locator("#pro-summary-starts")).toBeVisible();
});

test("two tabs: once the first pays, the second stops offering a second purchase", async ({ page, context }) => {
  const second = await context.newPage();
  await second.goto("/account/pro?plan=monthly&brazil=0");
  await expect(second.locator("#continue-to-payment")).toBeVisible();

  await subscribe(page);

  // The waiting tab switches by itself, with no reload, and keeps no way to pay again.
  await expect(second.locator("#current-plan")).toBeVisible({ timeout: 60_000 });
  await expect(second.locator("#continue-to-payment")).toHaveCount(0);
});

test("after the paid period ended the offers are back", async ({ page }) => {
  await payPix(page);
  await post(page, "/__test__/billing/paid-until", {
    paid_until: new Date(Date.now() - 86_400_000).toISOString(),
  });

  await page.goto("/account/pro?plan=monthly&brazil=1&method=pix");
  await expect(page.locator("#current-plan")).toHaveCount(0);
  await expect(page.locator("#pro-comparison")).toBeVisible();
  await expect(page.locator("#continue-to-payment")).toBeVisible();
});
