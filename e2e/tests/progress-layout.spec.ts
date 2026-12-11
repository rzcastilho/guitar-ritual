import { test, expect } from "@playwright/test";
import { expectNoPageHScroll } from "../support/layout";
import { NEAR_MIDNIGHT, WEDNESDAY_NOON_UTC, openProgress, seedProgressTempos, signInFresh } from "../support/progress";

// 027 SC-001, SC-004: the screen fits 320 wide, keeps 44 px targets and shows the totals in one view at 1440.

test.use({ timezoneId: "Asia/Tokyo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: WEDNESDAY_NOON_UTC });
  await signInFresh(page);
  await seedProgressTempos(page, [NEAR_MIDNIGHT, { ...NEAR_MIDNIGHT, bpm: 100, logged_at: "2026-12-08T10:00:00Z" }]);
});

test("no horizontal overflow at 320 and every target is at least 44 px", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  await openProgress(page);
  await expectNoPageHScroll(page);
  for (const selector of ["#progress-practice-today", "#nav-progress"]) {
    const box = await page.locator(selector).boundingBox();
    expect(box, selector).not.toBeNull();
    expect(box!.height, `${selector} height`).toBeGreaterThanOrEqual(44);
  }
});

test("at 1440 the three totals and the week share one view, aligned to the page container", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await openProgress(page);
  await expectNoPageHScroll(page);

  const stats = (await page.locator("#progress-stats").boundingBox())!;
  const week = (await page.locator("#progress-week").boundingBox())!;
  const header = (await page.locator("#progress-page-header").boundingBox())!;
  for (const [name, rect] of [["stats", stats], ["week", week]] as const) {
    expect(rect.y + rect.height, `${name} bottom within the first view`).toBeLessThanOrEqual(900);
  }
  expect(Math.abs(stats.x - header.x), "stats align with the header").toBeLessThanOrEqual(1);
  expect(Math.abs(week.x - header.x), "week aligns with the header").toBeLessThanOrEqual(1);

  const tiles = await Promise.all(
    ["minutes", "sessions", "tempos"].map(async (name) => (await page.locator(`#progress-stat-${name}`).boundingBox())!),
  );
  expect(new Set(tiles.map((t) => Math.round(t.y))).size, "the three tiles share one row").toBe(1);
});
