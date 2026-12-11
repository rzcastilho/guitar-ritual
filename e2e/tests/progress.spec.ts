import { test, expect } from "@playwright/test";
import { TUESDAY, TUESDAY_NOON } from "../support/practice";
import {
  NEAR_MIDNIGHT,
  WEDNESDAY_NOON_UTC,
  completeSession,
  openProgress,
  seedProgressTempos,
  seedThreeWeeks,
  signInFresh,
  weekLabel,
} from "../support/progress";

// 027: the weekly progress screen, end to end.

test.describe("São Paulo, Tuesday noon", () => {
  test.use({ timezoneId: "America/Sao_Paulo" });

  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
  });

  test("the main menu opens Progress", async ({ page }) => {
    await page.locator("#nav-progress").click();
    await expect(page).toHaveURL(/\/progress$/);
    await expect(page.locator("#progress-heading")).toBeVisible();
    await expect(page.locator("#nav-progress")).toHaveAttribute("aria-current", "page");
  });

  test("sample data first, real data after a completed session; the summary links to Progress", async ({ page }) => {
    await openProgress(page);
    await expect(page.locator("#progress-sample-tag")).toBeVisible();
    await expect(page.locator("#progress-stat-minutes-value")).toHaveText("135");
    await expect(page.locator("#progress-practice-today")).toHaveAttribute("href", "/practice");

    await completeSession(page, 1, TUESDAY);
    await page.locator("#practice-summary-progress-link").click();
    await expect(page).toHaveURL(/\/progress$/);
    await expect(page.locator("#progress-stats")).toBeVisible();
    await expect(page.locator("#progress-sample-tag")).toHaveCount(0);
    await expect(page.locator("#progress-stat-minutes-value")).toHaveText("5");
    await expect(page.locator("#progress-stat-sessions-value")).toHaveText("1");
    await expect(page.locator("#progress-no-tempos")).toBeVisible();
  });

  test("every day is reachable with Tab and names its minutes", async ({ page }) => {
    await completeSession(page, 1, TUESDAY);
    await openProgress(page);
    await page.locator("#progress-practice-today").focus();
    for (let guard = 0; guard < 40; guard++) {
      if (await page.locator("#progress-day-1").evaluate((node) => node === document.activeElement)) break;
      await page.keyboard.press("Tab");
    }
    for (let weekday = 1; weekday <= 7; weekday++) {
      const day = page.locator(`#progress-day-${weekday}`);
      await expect(day).toBeFocused();
      await expect(day).toHaveAttribute("aria-label", /^.+: \d+ min$/);
      if (weekday < 7) await page.keyboard.press("Tab");
    }
    await expect(page.locator("#progress-day-2")).toHaveAttribute("aria-label", /: 5 min$/);
    await expect(page.locator("#progress-day-2")).toHaveAttribute("data-today", "true");
  });
});

test.describe("a near-midnight entry follows the device's day", () => {
  for (const { zone, tempos } of [
    { zone: "Asia/Tokyo", tempos: "1" },
    { zone: "America/Sao_Paulo", tempos: "0" },
  ]) {
    test(`${zone} counts ${tempos} tempo this week`, async ({ browser }) => {
      const context = await browser.newContext({ timezoneId: zone });
      const page = await context.newPage();
      await page.clock.install({ time: WEDNESDAY_NOON_UTC });
      await signInFresh(page);
      await seedProgressTempos(page, [NEAR_MIDNIGHT]);
      await openProgress(page);
      await expect(page.locator("#progress-sample-tag")).toHaveCount(0);
      await expect(page.locator("#progress-stat-tempos-value")).toHaveText(tempos);
      await context.close();
    });
  }
});

// 028: browsing earlier weeks with the keyboard, history and reload.
test.describe("week navigation", () => {
  test.use({ timezoneId: "UTC" });

  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: WEDNESDAY_NOON_UTC });
    await signInFresh(page);
    await seedThreeWeeks(page);
    await openProgress(page);
  });

  test("keyboard, browser history and reload restore the week", async ({ page }) => {
    const current = await weekLabel(page).textContent();
    await expect(page.locator("#progress-week-next")).toHaveAttribute("aria-disabled", "true");

    await page.locator("#progress-week-previous").focus();
    await page.keyboard.press("Enter");
    await expect(page).toHaveURL(/\/progress\?week=2026-11-30$/);
    await expect(page.locator("#progress-stat-tempos-value")).toHaveText("1");
    await expect(page.locator("#progress-chart [data-today]")).toHaveCount(0);
    const previous = await weekLabel(page).textContent();
    expect(previous).not.toBe(current);

    await page.reload();
    await expect(page.locator("#progress-stats")).toBeVisible();
    await expect(weekLabel(page)).toHaveText(previous!);

    await page.goBack();
    await expect(page).toHaveURL(/\/progress$/);
    await expect(weekLabel(page)).toHaveText(current!);

    await page.goForward();
    await expect(weekLabel(page)).toHaveText(previous!);
  });
});
