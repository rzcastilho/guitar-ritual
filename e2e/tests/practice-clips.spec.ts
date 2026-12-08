import { test, expect } from "@playwright/test";
import { appRequests, countPlatformRequests, installFakePlayer, installHangingPlayer, playerPosition } from "../support/clip_player";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// US1 (007): the right clip during practice. The platform player is replaced by a fake that
// follows `page.clock` (research R-15), so nothing here touches the real platform.

test.use({ timezoneId: "America/Sao_Paulo" });

const CLIPS = [
  { video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: false },
  { video_id: "abcdefghijk", start: 10, end: 70, name: "Verse", loop: false },
];

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

test("lists the clips, cues the first paused, plays it and stops at its end", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: CLIPS }]);
  await openPractice(page);

  await expect(page.locator("#practice-material")).toBeVisible();
  await expect(page.locator("#practice-clips li")).toHaveCount(2);
  await expect(page.locator("#practice-clips button").first()).toHaveAttribute("aria-current", "true");
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

  await page.locator("#practice-player-play").click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  await page.clock.fastForward(31_000);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "finished");
});

test("picking the second clip plays it from its own start", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: CLIPS }]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

  await page.locator("#practice-clips button").nth(1).click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  await expect(page.locator("#practice-player-title")).toHaveText("Verse");
  expect(await playerPosition(page)).toBeGreaterThanOrEqual(10);
  expect(await playerPosition(page)).toBeLessThan(12);
});

test("a block without clips shows no section and never requests the platform", async ({ page }) => {
  await installFakePlayer(page);
  const requests = countPlatformRequests(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10 }]);
  await openPractice(page);

  await expect(page.locator("#practice-material")).toBeHidden();
  expect(requests()).toBe(0);
});

test("switching block stops the video; the summary hides the section", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [
    { day: 2, count: 1, duration_minutes: 5, clips: CLIPS },
    { day: 2, count: 1, duration_minutes: 5 },
  ]);
  await openPractice(page);
  await page.locator("#practice-clips button").nth(1).click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");

  const items = page.locator("#practice-blocks > li button");
  await items.nth(1).click();
  await expect(page.locator("#practice-material")).toBeHidden();
  await expect(page.locator("iframe[data-fake-youtube]")).toHaveCount(0);

  await items.nth(0).click();
  await expect(page.locator("#practice-material")).toBeVisible();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

  await page.locator("#practice-complete").click();
  await page.locator("#practice-blocks > li button").nth(1).click();
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect(page.locator("#practice-material")).toBeHidden();
});

test("the timer works while the player is still loading", async ({ page }) => {
  await installHangingPlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, clips: CLIPS }]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "loading");

  await page.locator("#practice-start").click();
  await expect(page.locator("#practice-pause")).toBeVisible();
  await page.clock.fastForward(3_000);
  await expect(page.locator("#practice-timer")).toHaveText("4:57");
});

test("no request reaches the app while a clip plays", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: CLIPS }]);
  await openPractice(page);
  const posts = appRequests(page);

  await page.locator("#practice-clips button").nth(1).click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  await page.clock.fastForward(5_000);
  expect(posts).toEqual([]);
});

// US2 (007): loop, speed, restart.
const LOOPING = [{ video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo", loop: true }];

test("loop 2:15–2:45 returns to 2:15 and loop off stops with Play again", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: LOOPING }]);
  await openPractice(page);
  await expect(page.locator("#practice-player-loop")).toHaveAttribute("aria-pressed", "true");

  await page.locator("#practice-player-play").click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  await page.clock.fastForward(31_000);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  const position = await playerPosition(page);
  expect(position).toBeGreaterThanOrEqual(135);
  expect(position).toBeLessThan(138);

  await page.locator("#practice-player-loop").click();
  await expect(page.locator("#practice-player-loop")).toHaveAttribute("aria-pressed", "false");
  await page.clock.fastForward(31_000);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "finished");
  await expect(page.locator("#practice-player-position")).toContainText("0:30");
  await expect(page.locator("#practice-player-play")).toHaveText(/./);
});

test("speed buttons, back to start, play/pause label, position and progress", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: CLIPS }]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

  const play = page.locator("#practice-player-play");
  const idleLabel = await play.textContent();
  await page.locator("#practice-player-speed-0\\.5").click();
  await expect(page.locator("#practice-player-speed-0\\.5")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#practice-player-speed-1")).toHaveAttribute("aria-pressed", "false");

  await play.click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  expect(await play.textContent()).not.toBe(idleLabel);
  await page.clock.runFor(10_000);
  // Half speed: 10 s of wall time is 5 s of video.
  await expect(page.locator("#practice-player-position")).toContainText("0:05");
  await expect(page.locator("#practice-player-progress")).toHaveAttribute("value", "5");

  await page.locator("#practice-player-restart").click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  await expect(page.locator("#practice-player-position")).toContainText("0:00");

  await play.click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "paused");
  expect(await play.textContent()).toBe(idleLabel);
});

test("the loop override is never persisted and sends nothing to the app", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: LOOPING }]);
  await openPractice(page);
  const posts = appRequests(page);

  await page.locator("#practice-player-loop").click();
  await expect(page.locator("#practice-player-loop")).toHaveAttribute("aria-pressed", "false");
  await page.locator("#practice-player-play").click();
  await page.clock.fastForward(3_000);
  expect(posts).toEqual([]);

  await openPractice(page);
  await expect(page.locator("#practice-player-loop")).toHaveAttribute("aria-pressed", "true");
});

test("Open on YouTube opens the clip start in a new tab and pauses the session player", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [
    { day: 2, count: 1, duration_minutes: 10, clips: [{ ...CLIPS[0], name: '<img src=x onerror="alert(1)">' }] },
  ]);
  await openPractice(page);

  await page.locator("#practice-player-play").click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");

  const link = page.locator("#practice-player-open");
  await expect(link).toHaveAttribute("href", "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s");
  await expect(link).toHaveAttribute("target", "_blank");
  // Stop the real navigation: the new tab would reach the actual platform.
  await page.context().route("https://www.youtube.com/watch**", (route) => route.fulfill({ status: 200, contentType: "text/html", body: "<title>stub</title>" }));
  const popup = page.waitForEvent("popup");
  await link.click();
  expect((await popup).url()).toContain("watch?v=dQw4w9WgXcQ&t=135s");

  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "paused");
  await expect(page.locator("#practice-clips button").first()).toHaveAttribute("aria-current", "true");
  await expect(page.locator("#practice-player-title")).toHaveText('<img src=x onerror="alert(1)">');
  await expect(page.locator("#practice-player img")).toHaveCount(0);
});
