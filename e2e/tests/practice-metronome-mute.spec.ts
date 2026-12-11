import { test, expect } from "@playwright/test";
import { installFakePlayer } from "../support/clip_player";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// US4: the metronome can fall silent while a 007 clip plays; grid and indicator never stop.

test.use({ timezoneId: "America/Sao_Paulo" });

const CLIPS = [{ video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: false }];

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await installFakePlayer(page);
  await seedPlan(page, [
    { day: 2, count: 1, duration_minutes: 10, tools: ["metronome"], start_bpm: 120, target_bpm: 140, clips: CLIPS },
  ]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");
});

const engine = (page: import("@playwright/test").Page) => page.locator("#practice-engine");

test("with the option off a playing clip does not mute", async ({ page }) => {
  await expect(page.locator("#metronome-mute-video")).toHaveAttribute("aria-pressed", "false");
  await page.locator("#metronome-toggle").click();
  await expect(engine(page)).toHaveAttribute("data-metronome-sound", "running");
  await page.locator("#practice-player-play").click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  await expect(engine(page)).toHaveAttribute("data-metronome-muted", "false");
});

test("with the option on, playing mutes within 1 s, the indicator continues and pausing resumes", async ({ page }) => {
  await page.locator("#metronome-mute-video").click();
  await expect(page.locator("#metronome-mute-video")).toHaveAttribute("aria-pressed", "true");
  await page.locator("#metronome-toggle").click();
  await expect(engine(page)).toHaveAttribute("data-metronome-sound", "running");

  await page.locator("#practice-player-play").click();
  await expect(engine(page)).toHaveAttribute("data-metronome-muted", "true", { timeout: 1000 });
  await expect(engine(page)).toHaveAttribute("data-metronome", "on");

  // The indicator keeps moving while silent.
  const seen = new Set<string>();
  for (let i = 0; i < 6; i++) {
    const current = await page.locator("#metronome-indicator [data-current]").getAttribute("data-beat");
    if (current) seen.add(current);
    await page.waitForTimeout(300);
  }
  expect(seen.size).toBeGreaterThan(1);

  await page.locator("#practice-player-play").click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "paused");
  await expect(engine(page)).toHaveAttribute("data-metronome-muted", "false");
});

test("the preference survives a reload", async ({ page }) => {
  await page.locator("#metronome-mute-video").click();
  await page.reload();
  await expect(page.locator("#metronome-mute-video")).toHaveAttribute("aria-pressed", "true");
});
