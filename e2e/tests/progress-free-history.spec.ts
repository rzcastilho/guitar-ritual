import { test, expect, type Page } from "@playwright/test";
import {
  WEDNESDAY_NOON_UTC,
  openProgress,
  seedCompletedSessions,
  seedProgressTempos,
  signInFresh,
  weekLabel,
} from "../support/progress";

// Feature 068, US5: Free looks back at the current week and the 3 before it; older weeks show the
// notice and no numbers, while tempo progress stays all-time (AC1 to AC5). The pinned Wednesday is
// 2026-12-09, so the Mondays are 12-07 (week 0), 11-30, 11-23, 11-16 (week 3), 11-09 (week 4, the
// first one hidden) and 10-05 (nine weeks back).
const MONDAYS = ["2026-12-07", "2026-11-30", "2026-11-23", "2026-11-16", "2026-11-09", "2026-11-02", "2026-10-26", "2026-10-19", "2026-10-12", "2026-10-05"];
const NINE_WEEKS_BACK = "2026-10-05";

async function setTier(page: Page, tier: "free" | "pro") {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/tier", { form: { tier, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

test.describe("progress: free history window", () => {
  test.use({ timezoneId: "UTC" });

  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: WEDNESDAY_NOON_UTC });
    await signInFresh(page);
    // One session and one tempo entry in each of the ten weeks; the oldest tempo is the slowest.
    await seedCompletedSessions(page, MONDAYS);
    await seedProgressTempos(
      page,
      MONDAYS.map((monday, index) => ({
        exercise_name: "Seeded exercise 1",
        bpm: 100 - index,
        logged_at: `${monday}T12:00:00Z`,
      })),
    );
    await setTier(page, "free");
    await openProgress(page);
  });

  test("the current week and the 3 before it open, the next one shows the notice and no numbers", async ({ page }) => {
    await expect(page.locator("#progress-history-limit")).toHaveCount(0);

    for (const monday of MONDAYS.slice(1, 4)) {
      await page.locator("#progress-week-previous").click();
      await expect(page).toHaveURL(new RegExp(`/progress\\?week=${monday}$`));
      await expect(page.locator("#progress-stats")).toBeVisible();
      await expect(page.locator("#progress-history-limit")).toHaveCount(0);
    }

    const lastVisible = await weekLabel(page).textContent();
    await page.locator("#progress-week-previous").click();
    await expect(page).toHaveURL(new RegExp(`/progress\\?week=${MONDAYS[4]}$`));

    const notice = page.locator("#progress-history-limit");
    await expect(notice).toBeVisible();
    await expect(notice).toHaveAttribute("role", "alert");
    await expect(page.locator("#progress-stats")).toHaveCount(0);
    await expect(page.locator("#progress-chart")).toHaveCount(0);
    expect(await weekLabel(page).textContent()).not.toBe(lastVisible);

    // One step past the floor and no further.
    await expect(page.locator("#progress-week-previous")).toHaveAttribute("aria-disabled", "true");
    await page.locator("#progress-week-previous").click({ force: true });
    await expect(page).toHaveURL(new RegExp(`/progress\\?week=${MONDAYS[4]}$`));
  });

  test("an address older than the floor shows the notice and no numbers, tempo stays all-time", async ({ page }) => {
    await page.goto(`/progress?week=${NINE_WEEKS_BACK}`);
    await expect(page.locator("#progress-heading")).toBeVisible();

    await expect(page.locator("#progress-history-limit")).toBeVisible();
    await expect(page.locator("#progress-stats")).toHaveCount(0);
    await expect(page.locator("[id^='progress-stat-']")).toHaveCount(0);
    await expect(page.locator("#progress-day-1")).toHaveCount(0);

    // All-time tempo: the first entry (nine weeks ago, 91 BPM) to the last (this week, 100 BPM).
    const row = page.locator("#progress-rows li").first();
    await expect(row).toBeVisible();
    await expect(row).toContainText("91");
    await expect(row).toContainText("100");
  });

  test("tempo rows and the streak are the same on the current week and on a hidden one", async ({ page }) => {
    const rows = await page.locator("#progress-rows").innerText();
    const streak = await page.locator("#progress-streak").innerText();

    await page.goto(`/progress?week=${NINE_WEEKS_BACK}`);
    await expect(page.locator("#progress-history-limit")).toBeVisible();

    expect(await page.locator("#progress-rows").innerText()).toBe(rows);
    expect(await page.locator("#progress-streak").innerText()).toBe(streak);
  });

  test("back on Pro every week opens", async ({ page }) => {
    await setTier(page, "pro");
    await page.goto(`/progress?week=${NINE_WEEKS_BACK}`);
    await expect(page.locator("#progress-stats")).toBeVisible();
    await expect(page.locator("#progress-history-limit")).toHaveCount(0);

    await page.goto(`/progress?week=${MONDAYS[4]}`);
    await expect(page.locator("#progress-stats")).toBeVisible();
    await expect(page.locator("#progress-history-limit")).toHaveCount(0);
  });
});
