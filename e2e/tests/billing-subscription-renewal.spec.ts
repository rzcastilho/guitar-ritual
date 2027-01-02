import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signIn } from "../support/auth";

// 071 US3: a failed renewal gives a grace of 7 days, then ends fairly. The simulator stands in for
// the payment company; the test routes report its failures and payments and move the clock. Sales
// stay open in this spec (only `billing-sales-closed` may close them); each test runs on a fresh
// account.

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

let email = "";

test.beforeEach(async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  email = `renewal-${id}@example.com`;
  await signIn(page, { sub: `renewal-${id}`, email, name: "Renewal Tester" });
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

async function emails(page: Page): Promise<Record<string, number>> {
  const response = await page.request.get(`/__test__/billing/emails?email=${encodeURIComponent(email)}`);
  expect(response.status()).toBe(200);
  return (await response.json()).emails;
}

async function failRenewal(page: Page) {
  await post(page, "/__test__/billing/renewal-failed", { email });
  await expect(page.locator("#subscription-grace")).toBeVisible({ timeout: 30_000 });
}

test.describe("English", () => {
  test.use({ locale: "en-US" });

  test("a failed renewal shows the notice live, with the end date and the way to fix it", async ({ page }) => {
    await subscribe(page);
    await expect(page.locator("#subscription-grace")).toHaveCount(0);

    // The screen is open while the company reports the failure: no reload.
    await failRenewal(page);
    await expect(page.locator("#subscription-grace")).toHaveAttribute("role", "alert");
    await expect(page.locator("#subscription-grace")).toHaveAttribute("data-ends-at", /\d{4}-\d{2}-\d{2}T/);
    await expect(page.locator("#change-card")).toBeVisible();
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "past_due");
    await expect(page.locator("#switch-unavailable")).toBeVisible();
    await expect.poll(async () => (await emails(page)).renewal_failed ?? 0).toBe(1);

    // Pro is still on: the account page is not the Free one.
    await page.goto("/account/subscription");
    await expect(page.locator("#subscription-grace")).toBeVisible();
    expect((await emails(page)).renewal_failed).toBe(1);
  });

  test("fixing it in time removes the notice, keeps Pro and adds one payment", async ({ page }) => {
    await subscribe(page);
    await failRenewal(page);
    const before = await page.locator("#payments li").count();

    await post(page, "/__test__/billing/renewal-paid", { email });

    await expect(page.locator("#subscription-grace")).toHaveCount(0, { timeout: 30_000 });
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
    await expect(page.locator("#subscription-next-charge")).toBeVisible();
    await expect(page.locator("#payments li")).toHaveCount(before + 1);
    // Charged once, told of the failure once, and the fix sends no email of its own.
    const sent = await emails(page);
    expect(sent.renewal_failed).toBe(1);
    expect(sent.renewal_not_fixed ?? 0).toBe(0);
  });

  test("not fixing it for 7 days ends the subscription with the reason, and deletes nothing", async ({ page }) => {
    await subscribe(page);
    await failRenewal(page);

    await post(page, "/__test__/billing/advance", { email, to: "grace_end" });

    await expect(async () => {
      await page.goto("/account/subscription");
      await expect(page.locator("#subscription-ended")).toHaveAttribute("data-reason", "renewal_failed", {
        timeout: 2_000,
      });
    }).toPass({ timeout: 30_000 });
    await expect(page.locator("#subscription-grace")).toHaveCount(0);
    await expect(page.locator("#subscription-next-charge")).toHaveCount(0);
    await expect(page.locator("#subscription-buy-again")).toHaveAttribute("href", "/account/pro");
    // The payment history is still there.
    await expect(page.locator("#payments li")).not.toHaveCount(0);
    await expect.poll(async () => (await emails(page)).renewal_not_fixed ?? 0).toBe(1);
  });

  test("a payment confirmed after the end is honored once: Pro until the date, no renewal", async ({ page }) => {
    await subscribe(page);
    await failRenewal(page);
    await post(page, "/__test__/billing/advance", { email, to: "grace_end" });
    await expect(async () => {
      await page.goto("/account/subscription");
      await expect(page.locator("#subscription-ended")).toHaveAttribute("data-reason", "renewal_failed", {
        timeout: 2_000,
      });
    }).toPass({ timeout: 30_000 });
    const before = await page.locator("#payments li").count();

    await post(page, "/__test__/billing/renewal-paid", { email });

    await expect(page.locator("#subscription-ends")).toBeVisible({ timeout: 30_000 });
    await expect(page.locator("#subscription-next-charge")).toHaveCount(0);
    await expect(page.locator("#payments li")).toHaveCount(before + 1);

    // Sending it again changes nothing: it is the same payment.
    await post(page, "/__test__/billing/renewal-paid", { email });
    await page.waitForTimeout(500);
    await page.reload();
    await expect(page.locator("#payments li")).toHaveCount(before + 1);
    expect((await emails(page)).renewal_not_fixed).toBe(1);
  });

  test("cancelling during the grace keeps Pro to its end and stops the notice", async ({ page }) => {
    await subscribe(page);
    await failRenewal(page);

    await page.locator("#cancel-subscription").click();
    await page.locator("#confirm-cancel").click();

    await expect(page.locator("#subscription-grace")).toHaveCount(0);
    await expect(page.locator("#subscription-ends")).toBeVisible();
    await expect(page.locator("#undo-cancel")).toBeVisible();
  });
});

test.describe("Português", () => {
  test.use({ locale: "pt-BR" });

  test("a renovação que falha mostra o aviso e some quando é paga", async ({ page }) => {
    await subscribe(page);
    await failRenewal(page);
    await expect(page.locator("#subscription-grace")).toContainText(/\d/);
    await post(page, "/__test__/billing/renewal-paid", { email });
    await expect(page.locator("#subscription-grace")).toHaveCount(0, { timeout: 30_000 });
  });
});
