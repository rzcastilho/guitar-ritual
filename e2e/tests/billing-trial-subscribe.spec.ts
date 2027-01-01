import { test, expect, type Page } from "@playwright/test";
import { dismissWelcome, signIn } from "../support/auth";
import { openShop, runTrialSweep, setTrial } from "../support/billing";
import { openPractice, seedPlan, todayWeekday } from "../support/practice";

// 072 US4: subscribing during the trial. A purchase on day 5 keeps Pro with no gap, converts the trial,
// removes the trial line at once and adds no days: the only email is 070's payment confirmation, and
// the original end date passes with nothing changed. Someone whose trial ended a few days ago and who
// then subscribes sees no trial offer either.

const DAY = 86_400_000;

test.use({ locale: "en-US" });
// The sales switch is shared by the whole server: one worker runs the file in order.
test.describe.configure({ mode: "serial" });

function persona() {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `trial-sub-${id}`, email: `trial-sub-${id}@example.com`, name: "Trial Subscriber" };
}

// Signed in with a trial that started `daysAgo` days ago, in `state`; returns the address and the end instant.
async function signedInWithTrial(page: Page, state: "running" | "ended", daysAgo: number) {
  const who = persona();
  await openShop(page);
  await signIn(page, who);
  await dismissWelcome(page);
  const startsAt = new Date(Date.now() - daysAgo * DAY);
  await setTrial(page, state, startsAt);
  return { email: who.email, endsAt: new Date(startsAt.getTime() + 14 * DAY) };
}

async function emails(page: Page, email: string): Promise<Record<string, number>> {
  const response = await page.request.get(`/__test__/billing/emails?email=${encodeURIComponent(email)}`);
  expect(response.status()).toBe(200);
  return (await response.json()).emails;
}

// The monthly card offer in dollars, through the simulated company's page, to the confirmation.
async function pay(page: Page) {
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//, { timeout: 20_000 });
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
}

test("a purchase on day 5 converts the trial: the note and the line go at once, one email, no change at the old end", async ({ page }) => {
  const { email, endsAt } = await signedInWithTrial(page, "running", 5);
  await seedPlan(page, [{ day: todayWeekday(), count: 1, duration_minutes: 10, tools: ["metronome"], start_bpm: 100, target_bpm: 120 }]);

  // Before paying: the sentence about the end date stands on the plans page, the menu shows the trial.
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#pro-trial-note")).toBeVisible();
  await expect(page.locator("#account-menu-trial")).toHaveCount(1);

  await pay(page);

  // The confirmation is on screen; within a second the trial line and the note are gone.
  await expect(page.locator("#account-menu-trial")).toHaveCount(0, { timeout: 1_000 });
  await expect(page.locator("#pro-trial-note")).toHaveCount(0, { timeout: 1_000 });

  // The one email is 070's confirmation; the trial sends none.
  await expect.poll(async () => (await emails(page, email)).payment_confirmation ?? 0).toBe(1);

  // Pro with no gap, on the original end date and after it: the sweep leaves a converted trial alone.
  // The sweep is global: other specs' trials on the same server may end in it, so the check is on
  // this account (its tools stay unlocked), not on the count of trials the sweep ended.
  await runTrialSweep(page, new Date(endsAt.getTime() - 72 * 3_600_000));
  await openPractice(page);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-locked-tools", "[]");
  await runTrialSweep(page, new Date(endsAt.getTime() + 60_000));
  await openPractice(page);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-locked-tools", "[]");

  await page.goto("/account/pro");
  await expect(page.locator("#pro-trial-note")).toHaveCount(0);
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-trial")).toHaveCount(0);

  const counts = await emails(page, email);
  expect(counts.payment_confirmation).toBe(1);
  expect(counts.trial_ending ?? 0).toBe(0);
});

test("an ended subscriber is offered no trial and gets the confirmation only", async ({ page }) => {
  // The trial ended two days ago, inside the conversion window: the payment still converts it.
  const { email } = await signedInWithTrial(page, "ended", 16);

  await page.goto("/account/pro?plan=monthly&brazil=0");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#pro-trial-note")).toHaveCount(0);
  await expect(page.locator("#account-menu-trial")).toHaveCount(0);

  await pay(page);

  await page.goto("/account/pro");
  await expect(page.locator("#pro-trial-note")).toHaveCount(0);
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-trial")).toHaveCount(0);
  await expect.poll(async () => (await emails(page, email)).payment_confirmation ?? 0).toBe(1);
});
