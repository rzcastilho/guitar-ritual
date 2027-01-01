import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signInFresh } from "../support/exercises";

// 070 US2: pay by card and become Pro. The simulated payment company's page stands in for the
// company's hosted page; the sales and confirmation test routes (T063) open the shop and send the
// signed confirmations the company would send. Each test runs on a fresh Free account.

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

const setTier = (page: Page, tier: "free" | "pro") => post(page, "/__test__/tier", { tier });

// The shop stays open: the switch is shared by every billing spec.
test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await setTier(page, "free");
});

test.use({ locale: "en-US" });

// Chooses the monthly card offer in dollars, ticks the age box and continues to the company page.
async function continueToCompanyPage(page: Page) {
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//);
}

function purchaseId(page: Page): string {
  const id = new URL(page.url()).searchParams.get("purchase");
  expect(id).toBeTruthy();
  return id as string;
}

test("paying returns to a confirmation and the account becomes Pro", async ({ page }) => {
  await continueToCompanyPage(page);
  await page.locator("#sim-pay").click();

  await expect(page).toHaveURL(/\/account\/pro\/return\?purchase=/);
  // The confirmation arrives on its own, with no reload, within the minute of SC-001.
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
  await expect(page.locator("#payment-confirmation-price")).toHaveText("US$5");
  await expect(page.locator("#payment-confirmation-next")).toBeVisible();
  await expect(page.locator("#payment-confirming")).toHaveCount(0);
  await expect(page.locator("#continue-to-payment")).toHaveCount(0);
});

test("a refused card changes nothing and offers the plans again", async ({ page }) => {
  await continueToCompanyPage(page);
  await page.locator("#sim-refuse").click();

  await expect(page.locator("#payment-refused")).toBeVisible({ timeout: 60_000 });
  await expect(page.locator("#pro-form")).toBeVisible();
  await expect(page.locator("#payment-confirmation")).toHaveCount(0);
});

test("leaving without paying shows the offers as before", async ({ page }) => {
  await continueToCompanyPage(page);
  await page.locator("#sim-leave").click();

  await expect(page).toHaveURL(/\/account\/pro\/return\?purchase=.*canceled=1/);
  await expect(page.locator("#pro-form")).toBeVisible();
  await expect(page.locator("#payment-confirming")).toHaveCount(0);
  await expect(page.locator("#payment-refused")).toHaveCount(0);
});

test("back before the confirmation shows confirming and offers no second purchase", async ({ page }) => {
  await continueToCompanyPage(page);
  // Leaving names the purchase in the address; opening that address without the "canceled" flag is
  // coming back while the company has not confirmed anything yet.
  await page.locator("#sim-leave").click();
  const id = purchaseId(page);

  await page.goto(`/account/pro/return?purchase=${id}`);
  await expect(page.locator("#payment-confirming")).toBeVisible();
  await expect(page.locator("#pro-form")).toHaveCount(0);
  await expect(page.locator("#continue-to-payment")).toHaveCount(0);
});

test("a renewal, even delivered twice, leaves Pro confirmed", async ({ page }) => {
  await continueToCompanyPage(page);
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });

  const id = purchaseId(page);
  await post(page, "/__test__/payments/confirm", { purchase_id: id, kind: "renewal" });
  // The same renewal delivered twice is counted once.
  await post(page, "/__test__/payments/confirm", { purchase_id: id, kind: "renewal", repeat: "2" });

  await page.reload();
  await expect(page.locator("#payment-confirmation")).toBeVisible();
});
