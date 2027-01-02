import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signIn } from "../support/auth";

// 071 US4: switch between monthly and yearly and see what I will pay. The simulator stands in for
// the payment company; the test routes move the clock, renew the subscription and count emails.
// Sales stay open in this spec (only `billing-sales-closed` may close them); each test runs on a
// fresh account. The price change before confirming changes a configured price, which is global
// to the server: it is covered by `subscription_live_switch_global_test.exs`, not here, so this
// spec never disturbs the specs that run next to it.

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

let email = "";

test.beforeEach(async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  email = `switch-${id}@example.com`;
  await signIn(page, { sub: `switch-${id}`, email, name: "Switch Tester" });
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await post(page, "/__test__/tier", { tier: "free" });
});

async function subscribe(page: Page, plan: "monthly" | "yearly" = "monthly") {
  await page.goto(`/account/pro?plan=${plan}&brazil=0`);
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

async function schedule(page: Page) {
  await page.locator("#switch-plan").click();
  await expect(page.locator("#switch-confirm")).toBeVisible();
  await page.locator("#confirm-switch").click();
  await expect(page.locator("#subscription-switch-scheduled")).toBeVisible();
}

async function plan(page: Page): Promise<string | null> {
  return page.locator("#subscription-summary").getAttribute("data-plan");
}

test.describe("English", () => {
  test.use({ locale: "en-US" });

  test("monthly to yearly: the summary first, nothing charged, scheduled, one email", async ({ page }) => {
    await subscribe(page);
    await expect(page.locator("#switch-confirm")).toHaveCount(0);

    await page.locator("#switch-plan").click();
    await expect(page.locator("#switch-confirm")).toBeVisible();
    await expect(page.locator("#switch-confirm-plan")).toBeVisible();
    await expect(page.locator("#switch-confirm-amount")).toContainText("39");
    await expect(page.locator("#switch-confirm-nothing-today")).toBeVisible();
    await expect(page.locator("#switch-confirm-date")).toBeVisible();

    // The first press changed nothing.
    await page.reload();
    await expect(page.locator("#switch-confirm")).toHaveCount(0);
    await expect(page.locator("#subscription-switch-scheduled")).toHaveCount(0);

    await schedule(page);
    await expect(page.locator("#subscription-result")).toHaveAttribute("role", "status");
    // Today's plan and the next charge are unchanged until the renewal.
    expect(await plan(page)).toBe("monthly");
    await expect(page.locator("#switch-plan")).toHaveCount(0);
    await expect(page.locator("#undo-switch")).toBeVisible();

    await expect.poll(async () => (await emails(page)).switch_scheduled ?? 0).toBe(1);

    // It is the server's state, not the page's.
    await page.reload();
    await expect(page.locator("#subscription-switch-scheduled")).toBeVisible();
  });

  test("keep my plan closes the summary and nothing is scheduled", async ({ page }) => {
    await subscribe(page);
    await page.locator("#switch-plan").click();
    await page.locator("#keep-plan").click();

    await expect(page.locator("#switch-confirm")).toHaveCount(0);
    await expect(page.locator("#switch-plan")).toBeVisible();
    // Only the purchase may have sent an email (its confirmation goes out in the background).
    expect(await emails(page)).toEqual({
      payment_confirmation: expect.any(Number),
      trial_announcement: 0,
      trial_ending: 0,
    });
  });

  test("undo keeps the plan; switching again is a new effect with its own email", async ({ page }) => {
    await subscribe(page);
    await schedule(page);
    await page.locator("#undo-switch").click();

    await expect(page.locator("#subscription-switch-scheduled")).toHaveCount(0);
    await expect(page.locator("#switch-plan")).toBeVisible();
    expect(await plan(page)).toBe("monthly");
    await expect.poll(async () => (await emails(page)).switch_undone ?? 0).toBe(1);

    await schedule(page);
    await expect.poll(async () => (await emails(page)).switch_scheduled ?? 0).toBe(2);
  });

  test("at the renewal the switch applies: yearly, then back to monthly", async ({ page }) => {
    await subscribe(page);
    await schedule(page);

    await post(page, "/__test__/billing/advance", { email, to: "period_end" });
    await post(page, "/__test__/billing/renewal-paid", { email });

    await expect(async () => {
      await page.goto("/account/subscription");
      await expect(page.locator("#subscription-summary")).toHaveAttribute("data-plan", "yearly", {
        timeout: 2_000,
      });
    }).toPass({ timeout: 30_000 });
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
    await expect(page.locator("#subscription-switch-scheduled")).toHaveCount(0);
    await expect(page.locator("#subscription-price")).toContainText("39");
    // Two payments now: the first month and the first year.
    await expect(page.locator("#payments li")).toHaveCount(2);

    // And back: yearly to monthly, at the monthly price.
    await page.locator("#switch-plan").click();
    await expect(page.locator("#switch-confirm-amount")).toContainText("5");
    await page.locator("#confirm-switch").click();
    await expect(page.locator("#subscription-switch-scheduled")).toHaveAttribute("data-plan", "monthly");
    await page.locator("#undo-switch").click();
    await expect(page.locator("#subscription-switch-scheduled")).toHaveCount(0);
  });

  test("a second tab follows, and pressing twice gives one effect and one email", async ({ page, context }) => {
    await subscribe(page);
    const other = await context.newPage();
    await other.goto("/account/subscription");
    await expect(other.locator(".phx-connected")).toBeVisible();
    await other.locator("#switch-plan").click();
    await expect(other.locator("#switch-confirm")).toBeVisible();

    await schedule(page);

    await expect(other.locator("#subscription-switch-scheduled")).toBeVisible();
    await expect(other.locator("#confirm-switch")).toHaveCount(0);

    await expect.poll(async () => (await emails(page)).switch_scheduled ?? 0).toBe(1);
    await page.waitForTimeout(500);
    expect((await emails(page)).switch_scheduled).toBe(1);
  });

  test("cancelling discards the scheduled switch and the switch is then unavailable", async ({ page }) => {
    await subscribe(page);
    await schedule(page);

    await page.locator("#cancel-subscription").click();
    await page.locator("#confirm-cancel").click();
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "cancelled");

    await expect(page.locator("#subscription-switch-scheduled")).toHaveCount(0);
    await expect(page.locator("#switch-plan")).toHaveCount(0);
    await expect(page.locator("#switch-unavailable")).toBeVisible();
  });

  test("not available during a grace", async ({ page }) => {
    await subscribe(page);
    await post(page, "/__test__/billing/renewal-failed", { email });

    await expect(async () => {
      await page.goto("/account/subscription");
      await expect(page.locator("#subscription-grace")).toBeVisible({ timeout: 2_000 });
    }).toPass({ timeout: 30_000 });

    await expect(page.locator("#switch-unavailable")).toBeVisible();
    await expect(page.locator("#switch-plan")).toHaveCount(0);
  });
});

test.describe("Português", () => {
  test.use({ locale: "pt-BR" });

  test("trocar para anual mostra o valor e a data antes de confirmar", async ({ page }) => {
    await subscribe(page);
    await page.locator("#switch-plan").click();
    await expect(page.locator("#switch-confirm-amount")).toContainText("39");
    await expect(page.locator("#switch-confirm-nothing-today")).toBeVisible();
    await page.locator("#confirm-switch").click();
    await expect(page.locator("#subscription-switch-scheduled")).toBeVisible();
    await page.locator("#undo-switch").click();
    await expect(page.locator("#subscription-switch-scheduled")).toHaveCount(0);
  });
});
