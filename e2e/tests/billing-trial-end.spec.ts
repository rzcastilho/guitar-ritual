import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { dismissWelcome } from "../support/auth";
import { openShop, runTrialSweep, setTrial } from "../support/billing";
import { openPractice, seedPlan, todayWeekday } from "../support/practice";

// 072 US3: the trial ends and the account becomes Free, losing nothing. The trial is put at 3 days,
// the sweep runs at the end instant through the test route, and the account is Free: the daily loop
// works, the plans page offers Pro with no trial sentence, and a practice session opened before the
// end keeps its tools until it is reloaded.

const DAY = 86_400_000;

test.use({ locale: "en-US", timezoneId: "America/Sao_Paulo" });
// The sales switch is shared by the whole server: one worker runs the file in order.
test.describe.configure({ mode: "serial" });

function persona() {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `trial-end-${id}`, email: `trial-end-${id}@example.com`, name: "Trial End" };
}

// Signed in with a trial that ends in 3 days; returns the instant it ends.
async function signedInWithTrialEndingIn3Days(page: Page) {
  await openShop(page);
  await signIn(page, persona());
  await dismissWelcome(page);
  const startsAt = new Date(Date.now() - 11 * DAY);
  await setTrial(page, "running", startsAt);
  return new Date(startsAt.getTime() + 14 * DAY);
}

async function lockedTools(page: Page) {
  return page.locator("#practice-engine").getAttribute("data-locked-tools");
}

test("at the end the account is Free, the daily loop works and the plans page offers Pro", async ({ page }) => {
  const endsAt = await signedInWithTrialEndingIn3Days(page);
  await seedPlan(page, [{ day: todayWeekday(), count: 1, duration_minutes: 10, tools: ["metronome"], start_bpm: 100, target_bpm: 120 }]);

  // Three days before: the notice is queued, the trial still runs.
  const notice = await runTrialSweep(page, new Date(endsAt.getTime() - 72 * 3_600_000));
  expect(notice.noticed).toBeGreaterThanOrEqual(1);
  await page.goto("/account/pro");
  await expect(page.locator("#pro-trial-note")).toBeVisible();

  // One minute past the end: Free.
  const end = await runTrialSweep(page, new Date(endsAt.getTime() + 60_000));
  expect(end.ended).toBeGreaterThanOrEqual(1);

  await page.goto("/account/pro");
  await expect(page.locator("#pro-trial-note")).toHaveCount(0);
  await expect(page.locator("#pro-pro-column")).toBeVisible();

  await openPractice(page);
  await expect(page.locator("#practice-start")).toBeVisible();
  expect(await lockedTools(page)).not.toBe("[]");
});

test("a practice session open across the end instant keeps its tools and shows Free after a reload", async ({ page }) => {
  const endsAt = await signedInWithTrialEndingIn3Days(page);
  await seedPlan(page, [{ day: todayWeekday(), count: 1, duration_minutes: 10, tools: ["metronome"], start_bpm: 100, target_bpm: 120 }]);

  await openPractice(page);
  expect(await lockedTools(page)).toBe("[]");
  await page.locator("#practice-start").click();

  const end = await runTrialSweep(page, new Date(endsAt.getTime() + 60_000));
  expect(end.ended).toBeGreaterThanOrEqual(1);

  // The session in progress is untouched: same tools, still running.
  await expect(page.locator("#practice-pause")).toBeVisible();
  expect(await lockedTools(page)).toBe("[]");

  await page.reload();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", /.+/);
  expect(await lockedTools(page)).not.toBe("[]");
});
