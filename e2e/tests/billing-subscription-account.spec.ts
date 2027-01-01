import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signIn } from "../support/auth";

// 071 US6: deleting the account or exporting the data covers the subscription. The confirmation
// says the subscription ends; the company is told to cancel at once; with the company down the
// deletion still completes and the cancellation is kept for retry; the export carries the
// subscription and payments and no card data. The simulator stands in for the company.
// Counts of the company's calls are node-wide, so each test compares before and after.

// One worker runs the file in order: the company switch of the "down" test is shared.
test.describe.configure({ mode: "serial" });

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

async function companyCalls(page: Page): Promise<{ cancels: number; cancel_pending: number }> {
  const response = await page.request.get("/__test__/billing/company-calls");
  expect(response.status()).toBe(200);
  return response.json();
}

async function subscribe(page: Page) {
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//, { timeout: 20_000 });
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
}

async function exported(page: Page): Promise<{ text: string; doc: any }> {
  await page.goto("/account/export");
  const text = await page.evaluate(async () => {
    const token = document.querySelector("meta[name='csrf-token']")!.getAttribute("content")!;
    const response = await fetch("/account/export", { method: "POST", headers: { "x-csrf-token": token }, credentials: "same-origin" });
    return response.text();
  });
  return { text, doc: JSON.parse(text) };
}

async function deleteAccount(page: Page) {
  await page.goto("/account/delete");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#account-delete-confirmation").fill("DELETE");
  await expect(page.locator("#account-delete-submit")).toBeEnabled();
  await page.locator("#account-delete-submit").click();
  await expect(page).toHaveURL(/\/sign-in$/);
  await expect(page.locator("#notice-account-deleted")).toBeVisible();
}

test.beforeEach(async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await signIn(page, { sub: `acct-${id}`, email: `acct-${id}@example.com`, name: "Account Tester" });
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await post(page, "/__test__/tier", { tier: "free" });
});

test.afterEach(async ({ page }) => {
  // Leave the company up for whatever runs next, whatever this test did.
  await page.goto("/sign-in");
  await post(page, "/__test__/payments/down", { on: "false" });
});

test.describe("English", () => {
  test.use({ locale: "en-US" });

  test("a never-paid account sees no subscription text and exports empty billing", async ({ page }) => {
    await page.goto("/account/delete");
    await expect(page.locator("#account-delete-title")).toBeVisible();
    await expect(page.locator("#delete-subscription-notice")).toHaveCount(0);

    const { doc } = await exported(page);
    expect(doc.format_version).toBe(2);
    expect(doc.billing).toEqual({ subscriptions: [], payments: [] });
  });

  test("the notice says the subscription ends, and deletion cancels it at the company at once", async ({ page }) => {
    await subscribe(page);
    await page.goto("/account/delete");
    await expect(page.locator(".phx-connected")).toBeVisible();

    const notice = page.locator("#delete-subscription-notice");
    await expect(notice).toBeVisible();
    await expect(notice).toContainText("subscription ends");
    await expect(notice).toContainText("nothing more will be charged");
    await expect(notice).toContainText("No refund");
    await expect(notice.locator("#delete-subscription-terms")).toHaveAttribute("href", /terms/);

    const before = await companyCalls(page);
    await deleteAccount(page);

    await expect.poll(async () => (await companyCalls(page)).cancels, { timeout: 30_000 }).toBe(before.cancels + 1);
    expect((await companyCalls(page)).cancel_pending).toBe(before.cancel_pending);
  });

  test("with the company down the deletion still completes and the cancellation is kept for retry", async ({ page }) => {
    await subscribe(page);
    await post(page, "/__test__/payments/down", { on: "true" });
    const before = await companyCalls(page);

    await deleteAccount(page);

    // The first attempt failed: the team is told once, and the company saw no cancellation yet.
    await expect
      .poll(async () => (await companyCalls(page)).cancel_pending, { timeout: 30_000 })
      .toBe(before.cancel_pending + 1);
    expect((await companyCalls(page)).cancels).toBe(before.cancels);
  });

  test("the export carries the subscription and the payment, and no card data", async ({ page }) => {
    await subscribe(page);
    await post(page, "/__test__/tier", { tier: "pro" });

    const { text, doc } = await exported(page);

    expect(doc.format_version).toBe(2);
    expect(doc.billing.subscriptions).toHaveLength(1);
    expect(doc.billing.subscriptions[0]).toMatchObject({ plan: "monthly", state: "active", currency: "usd" });
    expect(doc.billing.subscriptions[0].current_period_end).toMatch(/^\d{4}-\d{2}-\d{2}T/);
    expect(doc.billing.payments).toHaveLength(1);
    expect(doc.billing.payments[0]).toMatchObject({ plan: "monthly", currency: "usd", method: "card", state: "paid" });

    for (const forbidden of ["card_brand", "card_last4", "provider", "pi_", "sub_sim", "4242"]) {
      expect(text, forbidden).not.toContain(forbidden);
    }
  });
});

test.describe("Português", () => {
  test.use({ locale: "pt-BR" });

  test("the notice follows the account language", async ({ page }) => {
    await subscribe(page);
    await page.goto("/account/delete");
    await expect(page.locator("#delete-subscription-notice")).toContainText("assinatura");
  });
});
