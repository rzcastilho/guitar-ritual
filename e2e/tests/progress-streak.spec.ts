import { test, expect, type Page } from "@playwright/test";
import { expectNoPageHScroll } from "../support/layout";
import { emulateScheme } from "../support/theme";
import { WEDNESDAY_NOON_UTC, openProgress, seedCompletedSessions, signInFresh } from "../support/progress";

// 062 US2: the week streak block of the Progress screen, in each of its four states. The pinned
// day is Wednesday 2026-12-09 (week of Monday 2026-12-07), device zone UTC.

test.use({ timezoneId: "UTC" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: WEDNESDAY_NOON_UTC });
  await signInFresh(page);
});

const block = (page: Page) => page.locator("#progress-streak");

test("running: a session this week shows current, longest and today marked in text and shape", async ({ page }) => {
  await seedCompletedSessions(page, ["2026-12-08", "2026-12-01", "2026-11-24"]);
  await openProgress(page);

  await expect(block(page)).toHaveAttribute("data-state", "running");
  await expect(page.locator("#progress-streak-current")).toContainText("3");
  await expect(page.locator("#progress-streak-longest")).toContainText("3");
  await expect(page.locator("#progress-streak-keep")).toHaveCount(0);
  await expect(page.locator("#progress-streak-days > li")).toHaveCount(7);

  const today = page.locator("#progress-streak-day-3");
  await expect(today).toHaveAttribute("data-today", "true");
  await expect(today.locator(".week-streak-day-label")).toHaveText(/hoje/i);
  await expect(page.locator("#progress-streak-day-2")).toHaveAttribute("data-practiced", "true");
  await expect(page.locator("#progress-streak-day-2 .week-streak-mark")).toHaveText("✓");
  await expect(page.locator("#progress-streak-day-1")).toHaveAttribute("data-practiced", "false");
});

test("pending: an empty week so far keeps the number and shows the keep note, no zero", async ({ page }) => {
  await seedCompletedSessions(page, ["2026-12-01", "2026-11-24"]);
  await openProgress(page);

  await expect(block(page)).toHaveAttribute("data-state", "pending");
  await expect(page.locator("#progress-streak-current")).toContainText("2");
  await expect(page.locator("#progress-streak-keep")).toBeVisible();
  await expect(block(page)).not.toContainText(/\b0\b/);
});

test("ended: no current number, the last streak and the longest", async ({ page }) => {
  await seedCompletedSessions(page, ["2026-11-17", "2026-11-10"]);
  await openProgress(page);

  await expect(block(page)).toHaveAttribute("data-state", "ended");
  await expect(page.locator("#progress-streak-current")).toHaveCount(0);
  await expect(page.locator("#progress-streak-ended")).toContainText("2");
  await expect(page.locator("#progress-streak-longest")).toContainText("2");
  await expect(block(page)).not.toContainText(/\b0\b/);
});

test("none: only the invitation, with no number and no days", async ({ page }) => {
  await openProgress(page);

  await expect(block(page)).toHaveAttribute("data-state", "none");
  await expect(page.locator("#progress-streak-invite")).toBeVisible();
  await expect(page.locator("#progress-streak-current")).toHaveCount(0);
  await expect(page.locator("#progress-streak-days")).toHaveCount(0);
});

test("the week controls leave the block unchanged", async ({ page }) => {
  await seedCompletedSessions(page, ["2026-12-08", "2026-12-01", "2026-11-24", "2026-11-17"]);
  await openProgress(page);
  const before = await block(page).innerHTML();

  await page.locator("#progress-week-previous").click();
  await expect(page).toHaveURL(/week=2026-11-30/);
  await expect(page.locator("#progress-stats")).toBeVisible();
  expect(await block(page).innerHTML()).toBe(before);

  await page.locator("#progress-week-next").click();
  await expect(page).toHaveURL(/\/progress$/);
  expect(await block(page).innerHTML()).toBe(before);
});

test("keyboard focus goes current, then longest, then the days", async ({ page }) => {
  await seedCompletedSessions(page, ["2026-12-08", "2026-12-01"]);
  await openProgress(page);

  await page.locator("#progress-streak-current").focus();
  await page.keyboard.press("Tab");
  await expect(page.locator("#progress-streak-longest")).toBeFocused();
  await page.keyboard.press("Tab");
  await expect(page.locator("#progress-streak-days")).toBeFocused();
});

test("each day names itself and its state for assistive technology", async ({ page }) => {
  await seedCompletedSessions(page, ["2026-12-08", "2026-12-09"]);
  await openProgress(page);

  await expect(page.locator("#progress-streak-days")).toHaveAttribute("aria-label", /.+/);
  await expect(page.locator("#progress-streak-day-1 .progress-sr-only")).toHaveText(/^\S+$/);
  await expect(page.locator("#progress-streak-day-2 .progress-sr-only")).toHaveText(/,/);
  await expect(page.locator("#progress-streak-day-3 .progress-sr-only")).toHaveText(/,.+,|, .+/);
});

for (const width of [320, 1440]) {
  for (const scheme of ["light", "dark"] as const) {
    test(`no horizontal overflow at ${width} points in ${scheme}`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await emulateScheme(page, scheme);
      await seedCompletedSessions(page, ["2026-12-08", "2026-12-01", "2026-11-24"]);
      await openProgress(page);

      await expectNoPageHScroll(page);
      const box = (await page.locator("#progress-streak-days").boundingBox())!;
      const section = (await block(page).boundingBox())!;
      expect(box.x + box.width).toBeLessThanOrEqual(section.x + section.width + 1);
      for (let weekday = 1; weekday <= 7; weekday++) {
        const day = (await page.locator(`#progress-streak-day-${weekday}`).boundingBox())!;
        expect(day.width, `day ${weekday} width`).toBeGreaterThanOrEqual(36);
      }
    });
  }
}

// 062 US3: weeks, not days: practicing only on weekends keeps the run going.
test("weekends only: Saturday and Sunday sessions keep the streak, and a lone Sunday still counts", async ({ page }) => {
  await seedCompletedSessions(page, [
    "2026-11-08", // Sunday of the week of 11-02
    "2026-11-14", "2026-11-15",
    "2026-11-21", "2026-11-22",
    "2026-11-28", "2026-11-29",
    "2026-12-05", "2026-12-06",
  ]);
  await openProgress(page);

  await expect(block(page)).toHaveAttribute("data-state", "pending");
  await expect(page.locator("#progress-streak-current")).toContainText("5");
  await expect(page.locator("#progress-streak-longest")).toContainText("5");
  await expect(page.locator("#progress-streak-keep")).toBeVisible();
  await expect(page.locator("#progress-streak-days > li[data-practiced='true']")).toHaveCount(0);
});
