import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signIn } from "../support/auth";
import { TUESDAY_NOON, openPractice, practiceItems, seedPlan } from "../support/practice";

// 071 US7: the payment company is down or slow. The screen renders at once from the product's
// rows, says the data is last known, reports each unconfirmed action as not done, and practice
// and the tier are untouched. The simulator's `delay_ms` goes past the screen's bounded wait
// (`provider_wait_ms`, 5 s); each test runs on a fresh account and puts the company back up.

const WAIT_MS = 5_000;

// The company's down switch and delay are global to the server: the tests of this file take turns.
test.describe.configure({ mode: "serial" });

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

async function companyDown(page: Page, delayMs = 0) {
  await post(page, "/__test__/payments/down", { on: "true", delay_ms: String(delayMs) });
}

async function companyUp(page: Page) {
  await post(page, "/__test__/payments/down", { on: "false" });
}

let email = "";

test.beforeEach(async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  email = `down-${id}@example.com`;
  await signIn(page, { sub: `down-${id}`, email, name: "Down Tester" });
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await post(page, "/__test__/tier", { tier: "free" });
});

test.afterEach(async ({ page }) => {
  // Leave the company up for whatever runs next, whatever this test did.
  await page.goto("/sign-in");
  await companyUp(page);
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
  await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
}

test.describe("English", () => {
  test.use({ locale: "en-US" });

  test("slower than the wait: the screen is there at once, then marked last known", async ({ page }) => {
    await subscribe(page);
    await expect(page.locator("#subscription-last-known")).toHaveCount(0);

    await companyDown(page, WAIT_MS + 1_500);
    const started = Date.now();
    await page.goto("/account/subscription");
    await expect(page.locator("#subscription-summary")).toBeVisible();
    // The rows render without waiting for the company, and nothing is marked yet.
    expect(Date.now() - started).toBeLessThan(WAIT_MS);
    expect(await page.locator("#subscription-last-known").count()).toBe(0);

    await expect(page.locator("#subscription-last-known")).toBeVisible({ timeout: WAIT_MS * 3 });
    await expect(page.locator("#subscription-last-known")).toHaveAttribute("role", "status");
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
    await expect(page.locator("#payments")).toBeVisible();
  });

  test("down: each action is reported not done, with what it means, and nothing changes", async ({ page }) => {
    await subscribe(page);
    await companyDown(page);
    await page.goto("/account/subscription");
    await expect(page.locator("#subscription-last-known")).toBeVisible();

    await page.locator("#change-card").click();
    await expect(page.locator("#subscription-result")).toHaveAttribute("role", "alert");
    await expect(page.locator("#subscription-result")).toHaveAttribute("data-result", "card_not_done");

    await page.locator("#cancel-subscription").click();
    await page.locator("#confirm-cancel").click();
    await expect(page.locator("#subscription-result")).toHaveAttribute("data-result", "cancel_not_done");
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
    await expect(page.locator("#undo-cancel")).toHaveCount(0);

    await page.locator("#switch-plan").click();
    await page.locator("#confirm-switch").click();
    await expect(page.locator("#subscription-result")).toHaveAttribute("data-result", "switch_not_done");
    await expect(page.locator("#subscription-switch-scheduled")).toHaveCount(0);

    // A reload shows the same state: nothing was written.
    await page.reload();
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
    await expect(page.locator("#subscription-ends")).toHaveCount(0);
  });

  test("the company back up: the mark goes and the action works", async ({ page }) => {
    await subscribe(page);
    await companyDown(page);
    await page.goto("/account/subscription");
    await expect(page.locator("#subscription-last-known")).toBeVisible();

    await companyUp(page);
    await page.goto("/account/subscription");
    await expect(page.locator(".phx-connected")).toBeVisible();
    await expect(page.locator("#subscription-last-known")).toHaveCount(0);

    await page.locator("#cancel-subscription").click();
    await page.locator("#confirm-cancel").click();
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "cancelled");
  });

  test("a drift is corrected on the next read of the company", async ({ page }) => {
    await subscribe(page);
    await post(page, "/__test__/billing/state-mismatch", { email });

    await page.goto("/account/subscription");
    // The rows render first; the company's answer then corrects them.
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "cancelled");
    await expect(page.locator("#subscription-last-known")).toHaveCount(0);
    await expect(page.locator("#subscription-ends")).toBeVisible();
  });

  test("a practice session runs uninterrupted while the company is down (US7-3)", async ({ page }) => {
    await subscribe(page);
    await page.clock.install({ time: TUESDAY_NOON });
    await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }]);
    await companyDown(page, WAIT_MS + 1_500);

    await openPractice(page);
    const progress = await page.locator("#practice-progress-text").innerText();
    await page.locator("#practice-complete").click();
    await expect(page.locator("#practice-progress-text")).not.toHaveText(progress);
    await page.locator("#practice-start").click();
    await page.clock.runFor(30_000);
    await expect(practiceItems(page).nth(1)).toHaveAttribute("aria-pressed", "true");

    // The tier is kept: the subscription screen still knows a live subscription.
    await page.goto("/account/subscription");
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-kind", "card");
    await expect(page.locator("#subscription-ended")).toHaveCount(0);
  });
});

test.describe("Português", () => {
  test.use({ locale: "pt-BR" });

  test("empresa fora do ar: dados marcados como últimos conhecidos e ação não concluída", async ({ page }) => {
    await subscribe(page);
    await companyDown(page);
    await page.goto("/account/subscription");

    await expect(page.locator("#subscription-last-known")).toBeVisible();
    await page.locator("#cancel-subscription").click();
    await page.locator("#confirm-cancel").click();
    await expect(page.locator("#subscription-result")).toHaveAttribute("role", "alert");
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
  });
});
