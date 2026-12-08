import { test, expect } from "@playwright/test";
import { installBlockedPlayer, installFakePlayer, installHangingPlayer, playerPosition } from "../support/clip_player";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// US5 (007): failures never stall the session. The platform is replaced by the fake (R-15)
// or made unreachable; `page.clock` drives the 10 s load timeout.

test.use({ timezoneId: "America/Sao_Paulo" });

const GOOD = { video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: false };

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

for (const video_id of ["removed0001", "noembed0001"]) {
  test(`${video_id} says it can't be played here, with no retry, and other clips stay selectable`, async ({ page }) => {
    await installFakePlayer(page);
    await seedPlan(page, [
      { day: 2, count: 1, duration_minutes: 10, clips: [{ video_id, start: 5, end: 30, name: "Gone", loop: false }, GOOD] },
    ]);
    await openPractice(page);

    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "failed");
    await expect(page.locator("#practice-player-failure-text")).not.toContainText(/\b(100|101|150)\b/);
    await expect(page.locator("#practice-player-retry")).toBeHidden();
    await expect(page.locator("#practice-player-open")).toHaveAttribute("href", new RegExp(`v=${video_id}`));

    await page.locator("#practice-clips button").nth(1).click();
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  });
}

test("a blocked platform couldn't load within 10 s, offers Try again, and the timer keeps running", async ({ page }) => {
  await installBlockedPlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, clips: [GOOD] }]);
  await openPractice(page);

  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "failed");
  await expect(page.locator("#practice-player-retry")).toBeVisible();

  await page.locator("#practice-start").click();
  await page.clock.fastForward(3_000);
  await expect(page.locator("#practice-timer")).toHaveText("4:57");
});

test("a platform script that never answers fails as load after 10 s; the block still completes", async ({ page }) => {
  await installHangingPlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, clips: [GOOD] }]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "loading");

  await page.locator("#practice-start").click();
  await page.clock.fastForward(10_000);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "failed");
  await expect(page.locator("#practice-player-retry")).toBeVisible();

  await page.clock.fastForward(290_000);
  await expect(page.locator("#practice-timer")).toHaveText("0:00");
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
});

test("Try again after the platform recovers plays the clip", async ({ page }) => {
  let blocked = true;
  await installFakePlayer(page);
  await page.route("https://www.youtube.com/iframe_api", (route) => (blocked ? route.abort() : route.fallback()));
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, clips: [GOOD] }]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "failed");

  blocked = false;
  await page.locator("#practice-player-retry").click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
});

test("a clip past the video's real end finishes at the real end", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [
    {
      day: 2,
      count: 1,
      duration_minutes: 10,
      clips: [{ video_id: "short000001", start: 60, end: 1200, name: "Long", loop: false }, GOOD],
    },
  ]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

  await page.locator("#practice-player-play").click();
  await page.clock.runFor(152_000);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "finished");
  await expect(page.locator("#practice-player-position")).toContainText("2:30");
  expect(await playerPosition(page)).toBeLessThanOrEqual(210);

  await page.locator("#practice-clips button").nth(1).click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
});
