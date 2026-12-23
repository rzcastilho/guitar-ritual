import { test, expect } from "@playwright/test";
import { activatePlan, deactivatePlan } from "../support/plans";
import { TUESDAY, TUESDAY_NOON, openPractice, seedPlan, sessionsOn, signInFresh } from "../support/practice";

// US1 (053): Practice opens one combined session from every active plan, grouped under the
// plan names; it saves, resumes after a reload and completes as one history entry.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

test("two active plans show two named groups in name order, with continuous numbers", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }], { name: "Beta", active: true });
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 10 }], { name: "Alpha", active: true });
  await openPractice(page);

  const groups = page.locator("#practice-blocks section.practice-plan-group");
  await expect(groups).toHaveCount(2);
  await expect(groups.nth(0).locator("h3")).toHaveText("Alpha");
  await expect(groups.nth(1).locator("h3")).toHaveText("Beta");
  await expect(groups.nth(0)).toHaveAttribute("aria-label", "Blocos de Alpha");
  await expect(groups.nth(0).locator(".practice-block-item")).toHaveCount(3);
  await expect(groups.nth(1).locator(".practice-block-item")).toHaveCount(2);
  await expect(page.locator("#practice-blocks .practice-block-number").nth(3)).toHaveText("4");
  await expect(page.locator("#practice-total")).toHaveText("40 min");
});

test("one active plan shows no group heading", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 5 }], { name: "Solo", active: true });
  await openPractice(page);
  await expect(page.locator(".practice-plan-group")).toHaveCount(0);
  await expect(page.locator("#practice-blocks > li")).toHaveCount(3);
});

test("progress persists across a reload, then the session records one history entry", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }], { name: "Alpha", active: true });
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10 }], { name: "Beta", active: true });
  await openPractice(page);

  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-blocks .practice-block").first()).toHaveAttribute("data-status", "completed");

  await openPractice(page);
  await expect(page.locator("#practice-blocks .practice-block").first()).toHaveAttribute("data-status", "completed");
  await expect(page.locator("#practice-blocks .practice-block").nth(1)).not.toHaveAttribute("data-status", "completed");

  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");

  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  const [session] = await sessionsOn(page, TUESDAY);
  expect({ blocks: session.block_count, minutes: session.minutes }).toEqual({ blocks: 2, minutes: 15 });
});

test("3 plans x 30 blocks load, save, resume and complete as one session", async ({ page }) => {
  for (const name of ["Alpha", "Beta", "Gamma"]) {
    await seedPlan(page, [{ day: 2, count: 30, duration_minutes: 5 }], { name, active: true });
  }
  await openPractice(page);
  await expect(page.locator("#practice-blocks .practice-block-item")).toHaveCount(90);
  await expect(page.locator("#practice-blocks section.practice-plan-group")).toHaveCount(3);

  for (let i = 0; i < 10; i++) await page.locator("#practice-complete").click();
  await openPractice(page);
  await expect(page.locator("#practice-blocks .practice-block[data-status='completed']")).toHaveCount(10);

  for (let i = 0; i < 80; i++) await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  const [session] = await sessionsOn(page, TUESDAY);
  expect({ blocks: session.block_count, minutes: session.minutes }).toEqual({ blocks: 90, minutes: 450 });
});

// US3 (053): rest days and the day picker count every active plan.

test("the rest-day picker counts the blocks of every active plan", async ({ page }) => {
  await seedPlan(page, [{ day: 3, count: 3, duration_minutes: 5 }], { name: "Alpha", active: true });
  await seedPlan(page, [{ day: 3, count: 4, duration_minutes: 5 }, { day: 5, count: 1, duration_minutes: 5 }], {
    name: "Beta",
    active: true,
  });
  await openPractice(page, "rest");

  await expect(page.locator("#practice-rest-day-3 .practice-rest-day-count")).toHaveText("7 blocos");
  await expect(page.locator("#practice-rest-day-5 .practice-rest-day-count")).toHaveText("1 bloco");
  await expect(page.locator("#practice-rest-day-1")).toHaveAttribute("aria-disabled", "true");

  await page.locator("#practice-rest-day-3").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await expect(page.locator("#practice-blocks .practice-block-item")).toHaveCount(7);
  await expect(page.locator("#practice-blocks section.practice-plan-group")).toHaveCount(2);
});

test("a day with blocks in one plan only is not a rest day; deactivating that plan makes it one", async ({ page }) => {
  await seedPlan(page, [], { name: "Alpha", active: true });
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 5 }], { name: "Beta", active: true });

  await openPractice(page);
  await expect(page.locator("#practice-blocks .practice-block-item")).toHaveCount(3);
  await expect(page.locator(".practice-plan-group")).toHaveCount(0);

  await deactivatePlan(page, "Beta");
  await openPractice(page, "rest");
  await expect(page.locator("#practice-rest-days button[aria-disabled='true']")).toHaveCount(7);
  await expect(page.locator("#practice-rest-empty")).toBeVisible();
});

// US4 (053): deactivating a plan keeps its saved progress; reactivating it brings it back.

test("deactivate a plan, practice the other, reactivate: the first plan's progress is back", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }], { name: "Alpha", active: true });
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }], { name: "Beta", active: true });
  await openPractice(page);

  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-blocks .practice-block[data-status='completed']")).toHaveCount(1);

  await deactivatePlan(page, "Alpha");
  await openPractice(page);
  await expect(page.locator("#practice-blocks .practice-block-item")).toHaveCount(2);
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-blocks .practice-block[data-status='completed']")).toHaveCount(1);

  await activatePlan(page, "Alpha");
  await openPractice(page);
  await expect(page.locator("#practice-blocks .practice-block-item")).toHaveCount(4);
  const groups = page.locator("#practice-blocks section.practice-plan-group");
  await expect(groups.nth(0).locator(".practice-block[data-status='completed']")).toHaveCount(1);
  await expect(groups.nth(1).locator(".practice-block[data-status='completed']")).toHaveCount(1);
});
