import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signIn } from "../support/auth";
import { openPractice, seedPlan, timerSeconds, todayWeekday } from "../support/practice";

// 070 US7: a payment problem never touches practice. A practice session runs in one tab with its
// timer and metronome going; the payment trouble (company down, refused card, failed email, Pro
// granted, offline) happens in another tab of the same account, and the session never notices.
// The test routes of T063 open the shop, switch the company down and send its confirmations.

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

test.use({ locale: "en-US", timezoneId: "America/Sao_Paulo" });
// One worker runs the file in order: the company switch of the "down" test is shared.
test.describe.configure({ mode: "serial" });

// A practice session with the metronome on and the timer running, in its own tab.
async function runPractice(page: Page) {
  await seedPlan(page, [
    { day: todayWeekday(), count: 1, duration_minutes: 10, tools: ["metronome"], start_bpm: 100, target_bpm: 120 },
  ]);
  await openPractice(page);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  await page.locator("#practice-start").click();
}

// The session is still running: the metronome is on and the timer has moved on since `before`.
async function expectPracticeUntouched(page: Page, before: number) {
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  await expect.poll(() => timerSeconds(page), { timeout: 15_000 }).toBeLessThan(before);
  await expect(page.locator("#practice-pause")).toBeVisible();
}

async function chooseCard(page: Page) {
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
}

// The account's own address, so a failing mailbox for it touches no other spec.
let email = "";

test.beforeEach(async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  email = `billing-failures-${id}@example.com`;
  await signIn(page, { sub: `billing-failures-${id}`, email, name: "Billing Failures" });
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await post(page, "/__test__/tier", { tier: "free" });
});

test("the company being down says nothing was charged and practice goes on", async ({ page, context }) => {
  await runPractice(page);
  const before = await timerSeconds(page);

  const buying = await context.newPage();
  // The company switch is shared by the whole suite, so it is on only while this tab buys.
  await post(page, "/__test__/payments/down", { on: "true" });
  try {
    await chooseCard(buying);
    await expect(buying.locator("#payment-not-started")).toBeVisible();
  } finally {
    await post(page, "/__test__/payments/down", { on: "false" });
  }
  await expect(buying).toHaveURL(/\/account\/pro/);
  await expect(buying.locator("#continue-to-payment")).toBeVisible();
  await expect(buying.locator("#payment-confirmation")).toHaveCount(0);

  await expectPracticeUntouched(page, before);
});

test("a refused card changes nothing in the session", async ({ page, context }) => {
  await runPractice(page);
  const before = await timerSeconds(page);

  const buying = await context.newPage();
  await chooseCard(buying);
  await expect(buying).toHaveURL(/\/__simulated_payments\/checkout\//);
  await buying.locator("#sim-refuse").click();

  await expect(buying.locator("#payment-refused")).toBeVisible({ timeout: 60_000 });
  await expect(buying.locator("#pro-form")).toBeVisible();

  await expectPracticeUntouched(page, before);
});

test("a failed confirmation email leaves the account Pro", async ({ page, context }) => {
  const rejected = await page.request.post("/__test__/reminders/mailbox/reject", { data: { email } });
  expect(rejected.status()).toBe(204);

  const buying = await context.newPage();
  await chooseCard(buying);
  await buying.locator("#sim-pay").click();

  await expect(buying.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
  await buying.reload();
  await expect(buying.locator("#payment-confirmation")).toBeVisible();
  await expect(buying.locator("#continue-to-payment")).toHaveCount(0);
});

test("Pro granted during a session does not stop the timer or the metronome", async ({ page, context }) => {
  await runPractice(page);
  const before = await timerSeconds(page);

  const buying = await context.newPage();
  await chooseCard(buying);
  await buying.locator("#sim-pay").click();
  await expect(buying.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });

  // The running screen keeps its own view: same block, timer still counting down, metronome on,
  // no reload and no message; the new tier shows on the next visit only.
  await expectPracticeUntouched(page, before);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
});

test("offline, the plans page says a connection is needed to buy", async ({ page, context }) => {
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#pro-offline")).toBeHidden();

  // The socket of a page already open stays up under `setOffline`, so it is closed as a lost
  // connection would close it.
  await context.setOffline(true);
  await page.evaluate(() => (window as unknown as { liveSocket: { disconnect(): void } }).liveSocket.disconnect());
  await expect(page.locator("#pro-offline")).toBeVisible();
  await expect(page.locator("#pro-offline")).toHaveAttribute("role", "status");
  await expect(page.locator("#continue-to-payment")).toHaveAttribute("aria-disabled", "true");

  await context.setOffline(false);
  await page.evaluate(() => (window as unknown as { liveSocket: { connect(): void } }).liveSocket.connect());
  await expect(page.locator("#pro-offline")).toBeHidden();
  await expect(page.locator("#continue-to-payment")).not.toHaveAttribute("aria-disabled", "true");
});
