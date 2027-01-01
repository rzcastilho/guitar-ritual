import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signInFresh } from "../support/exercises";

// 071 US1: the Subscription screen for every account that ever paid. The simulator stands in for
// the payment company; the sales and tier test routes keep the shop open and the account Free.
// Each test runs on a fresh account. Sales are never closed here (only `billing-sales-closed` may).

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

async function subscribe(page: Page, plan: "monthly" | "yearly", brazil: "0" | "1") {
  await page.goto(`/account/pro?plan=${plan}&brazil=${brazil}`);
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//, { timeout: 20_000 });
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
}

async function payPix(page: Page) {
  await page.goto("/account/pro?plan=monthly&brazil=1&method=pix");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page.locator("#pix-pending")).toBeVisible();
  const id = await page.locator("#pix-pending").getAttribute("data-purchase-id");
  await post(page, "/__test__/payments/confirm", { purchase_id: id as string, kind: "paid" });
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
}

test.describe("English", () => {
  test.use({ locale: "en-US" });

  test("a card subscriber sees plan, price, method, next charge and the payment list", async ({ page }) => {
    await subscribe(page, "yearly", "0");
    await page.goto("/account/subscription");

    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-plan", "yearly");
    await expect(page.locator("#subscription-price")).toHaveText("US$39");
    await expect(page.locator("#subscription-next-charge")).toBeVisible();
    await expect(page.locator("#subscription-ends")).toHaveCount(0);
    await expect(page.locator("#subscription-ended")).toHaveCount(0);
    await expect(page.locator("#payments li")).toHaveCount(1);
    await expect(page.locator("[id^='receipt-link-']")).toHaveCount(1);
    await expect(page.locator("#subscription-terms a")).toHaveCount(2);
  });

  test("a Pix buyer sees when Pro ends and can buy another period", async ({ page }) => {
    await payPix(page);
    await page.goto("/account/subscription");

    await expect(page.locator("#subscription-method")).toHaveText("Pix");
    await expect(page.locator("#subscription-ends")).toBeVisible();
    await expect(page.locator("#subscription-next-charge")).toHaveCount(0);
    await expect(page.locator("#buy-another-period")).toHaveAttribute("href", "/account/pro");
  });

  test("an account whose period ended sees why and a way back", async ({ page }) => {
    await payPix(page);
    await post(page, "/__test__/billing/paid-until", {
      paid_until: new Date(Date.now() - 86_400_000).toISOString(),
    });
    await post(page, "/__test__/tier", { tier: "free" });
    await page.goto("/account/subscription");

    await expect(page.locator("#subscription-ended")).toBeVisible();
    await expect(page.locator("#subscription-ended a")).toHaveAttribute("href", "/account/pro");
    await expect(page.locator("#payments li")).toHaveCount(1);
  });

  test("a never-paid account with sales open is sent to the plans page", async ({ page }) => {
    await page.goto("/account/subscription");
    await expect(page).toHaveURL(/\/account\/pro$/);
  });

  test("the account menu leads to the screen once the account paid", async ({ page }) => {
    await subscribe(page, "monthly", "0");
    await page.goto("/practice");
    await page.locator("#account-menu-trigger").click();
    await expect(page.locator("#account-menu-pro")).toHaveCount(0);
    await page.locator("#account-menu-subscription").click();
    await expect(page).toHaveURL(/\/account\/subscription$/);
  });
});

test.describe("Portuguese", () => {
  test.use({ locale: "pt-BR" });

  test("the screen is in Portuguese with the price in reais", async ({ page }) => {
    await subscribe(page, "monthly", "1");
    await page.goto("/account/subscription");

    await expect(page.locator("#subscription-title")).toHaveText("Assinatura");
    await expect(page.locator("#subscription-price")).toContainText("R$");
    await expect(page.locator("#subscription-next-charge")).toContainText("Próxima cobrança");
  });
});
