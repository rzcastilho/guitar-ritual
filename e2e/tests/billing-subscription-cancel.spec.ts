import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signIn } from "../support/auth";

// 071 US2: cancel in two presses and change my mind. The simulator stands in for the payment
// company; the test routes move the clock and count emails. Sales stay open in this spec (only
// `billing-sales-closed` may close them); each test runs on a fresh account.

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

let email = "";

test.beforeEach(async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  email = `cancel-${id}@example.com`;
  await signIn(page, { sub: `cancel-${id}`, email, name: "Cancel Tester" });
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

async function cancel(page: Page) {
  await page.locator("#cancel-subscription").click();
  await expect(page.locator("#cancel-confirm")).toBeVisible();
  await page.locator("#confirm-cancel").click();
  await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "cancelled");
}

test.describe("English", () => {
  test.use({ locale: "en-US" });

  test("two presses cancel: Pro to the end of the period, no next charge, one email", async ({ page }) => {
    await subscribe(page);
    await expect(page.locator("#subscription-next-charge")).toBeVisible();

    await page.locator("#cancel-subscription").click();
    await expect(page.locator("#cancel-confirm")).toBeVisible();
    await expect(page.locator("#cancel-confirm-last-day")).toBeVisible();
    await expect(page.locator("#cancel-confirm-terms")).toBeVisible();
    // The first press changed nothing.
    await page.reload();
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");

    await cancel(page);
    await expect(page.locator("#subscription-result")).toHaveAttribute("role", "status");
    await expect(page.locator("#subscription-ends")).toBeVisible();
    await expect(page.locator("#subscription-next-charge")).toHaveCount(0);
    await expect(page.locator("#undo-cancel")).toBeVisible();

    await expect.poll(async () => (await emails(page)).cancellation_confirmed ?? 0).toBe(1);
  });

  test("keep my subscription closes the confirmation and nothing changes", async ({ page }) => {
    await subscribe(page);
    await page.locator("#cancel-subscription").click();
    await page.locator("#keep-subscription").click();

    await expect(page.locator("#cancel-confirm")).toHaveCount(0);
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
    // Only the purchase may have sent an email (its confirmation goes out in the background).
    expect(await emails(page)).toEqual({
      payment_confirmation: expect.any(Number),
      trial_announcement: 0,
      trial_ending: 0,
    });
  });

  test("undo keeps the subscription and the next charge date", async ({ page }) => {
    await subscribe(page);
    const nextCharge = await page.locator("#subscription-next-charge").innerText();

    await cancel(page);
    await page.locator("#undo-cancel").click();

    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
    await expect(page.locator("#subscription-next-charge")).toHaveText(nextCharge);
    await expect(page.locator("#undo-cancel")).toHaveCount(0);
    await expect.poll(async () => (await emails(page)).cancellation_undone ?? 0).toBe(1);
  });

  test("a second tab follows, and pressing twice gives one effect and one email", async ({ page, context }) => {
    await subscribe(page);
    const other = await context.newPage();
    await other.goto("/account/subscription");
    await expect(other.locator(".phx-connected")).toBeVisible();
    await other.locator("#cancel-subscription").click();
    await expect(other.locator("#cancel-confirm")).toBeVisible();

    await cancel(page);

    // The other tab learns of it without a reload; its confirmation has nothing left to confirm.
    await expect(other.locator("#subscription-summary")).toHaveAttribute("data-state", "cancelled");
    await expect(other.locator("#confirm-cancel")).toHaveCount(0);

    await expect.poll(async () => (await emails(page)).cancellation_confirmed ?? 0).toBe(1);
    await page.waitForTimeout(500);
    expect((await emails(page)).cancellation_confirmed).toBe(1);
  });

  test("at the end of the period the subscription ends with its reason and Pro goes", async ({ page }) => {
    await subscribe(page);
    await cancel(page);

    await post(page, "/__test__/billing/advance", { email, to: "period_end" });

    await expect(async () => {
      await page.goto("/account/subscription");
      await expect(page.locator("#subscription-ended")).toHaveAttribute("data-reason", "cancelled", {
        timeout: 2_000,
      });
    }).toPass({ timeout: 30_000 });
    await expect(page.locator("#subscription-next-charge")).toHaveCount(0);
    await expect(page.locator("#subscription-buy-again")).toHaveAttribute("href", "/account/pro");
    expect((await emails(page)).cancellation_confirmed).toBe(1);
  });
});

test.describe("Português", () => {
  test.use({ locale: "pt-BR" });

  test("cancelar em dois passos mostra o fim do Pro e permite desfazer", async ({ page }) => {
    await subscribe(page);
    await cancel(page);
    await expect(page.locator("#subscription-ends")).toBeVisible();
    await page.locator("#undo-cancel").click();
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
  });
});
