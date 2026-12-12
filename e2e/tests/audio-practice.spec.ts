import { test, expect, type Page } from "@playwright/test";
import {
  AUDIO_HOST,
  installAbortedHost,
  installHtmlHost,
  installNoCorsHost,
  installNotFoundHost,
  installPlayableHost,
} from "../support/audio";
import { installFakePlayer } from "../support/clip_player";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// US4 (025): the audio list and player of the session (quickstart § 3, scenario 4). The audio host
// is simulated with `page.route`; the practice clock is `page.clock`, the audio element is real.

test.use({ timezoneId: "America/Sao_Paulo" });

const ITEM = { url: `${AUDIO_HOST}/track.wav`, start: 1, end: 2, name: "Backing A" };
const player = (page: Page) => page.locator("#practice-audio-player");
const engine = (page: Page) => page.locator("#practice-engine");

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

test("lists the audio selected and paused, with no request before play", async ({ page }) => {
  await installPlayableHost(page);
  const requests: string[] = [];
  page.on("request", (request) => {
    if (request.url().startsWith(AUDIO_HOST)) requests.push(request.url());
  });
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, audio: [ITEM, { url: `${AUDIO_HOST}/two.wav` }] }]);
  await openPractice(page);

  await expect(page.locator("#practice-material")).toBeVisible();
  await expect(page.locator("#practice-audio-list li")).toHaveCount(2);
  await expect(page.locator("#practice-audio-list button").first()).toHaveAttribute("aria-current", "true");
  await expect(page.locator("#practice-audio-title")).toHaveText("Backing A");
  await expect(player(page)).toHaveAttribute("data-status", "cued");
  await expect(page.locator("#practice-audio-position")).toHaveText("0:00 / 0:01");
  await page.waitForTimeout(500);
  expect(requests).toEqual([]);
});

test("plays inside the interval, stops at its end and offers Play again", async ({ page }) => {
  await installPlayableHost(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, audio: [ITEM] }]);
  await openPractice(page);

  await page.locator("#practice-audio-play").click();
  await expect(player(page)).toHaveAttribute("data-status", "playing");
  await expect(page.locator("#practice-audio-play")).toHaveAttribute("aria-pressed", "true");
  await expect(player(page)).toHaveAttribute("data-status", "finished", { timeout: 5_000 });
  await expect(page.locator("#practice-audio-play")).toContainText(/Play again|Tocar de novo/);

  await page.locator("#practice-audio-play").click();
  await expect(player(page)).toHaveAttribute("data-status", "playing");
});

test("with the option on, a playing item mutes the metronome and the end resumes it", async ({ page }) => {
  await installPlayableHost(page);
  await seedPlan(page, [
    { day: 2, count: 1, duration_minutes: 10, tools: ["metronome"], start_bpm: 120, target_bpm: 140, audio: [ITEM] },
  ]);
  await openPractice(page);

  await page.locator("#metronome-mute-video").click();
  await expect(page.locator("#metronome-mute-video")).toHaveAttribute("aria-pressed", "true");
  await page.locator("#metronome-toggle").click();
  await expect(engine(page)).toHaveAttribute("data-metronome-sound", "running");

  await page.locator("#practice-audio-play").click();
  await expect(engine(page)).toHaveAttribute("data-metronome-muted", "true", { timeout: 1_000 });
  await expect(engine(page)).toHaveAttribute("data-metronome", "on");
  await expect(player(page)).toHaveAttribute("data-status", "finished", { timeout: 5_000 });
  await expect(engine(page)).toHaveAttribute("data-metronome-muted", "false", { timeout: 1_000 });
});

const FAILING = [
  ["an HTML page", installHtmlHost],
  ["a missing file (404)", installNotFoundHost],
  ["an aborted request", installAbortedHost],
] as const;

for (const [label, install] of FAILING) {
  test(`${label} shows the notice with the link, and the timer keeps counting`, async ({ page }) => {
    await install(page);
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, audio: [{ url: `${AUDIO_HOST}/bad.mp3` }] }]);
    await openPractice(page);

    await page.locator("#practice-audio-play").click();
    await expect(player(page)).toHaveAttribute("data-status", "failed");
    await expect(page.locator("#practice-audio-failure")).toBeVisible();
    const open = page.locator("#practice-audio-open");
    await expect(open).toHaveAttribute("href", `${AUDIO_HOST}/bad.mp3`);
    await expect(open).toHaveAttribute("target", "_blank");
    await expect(open).toHaveAttribute("rel", /noopener/);
    await expect(open).toHaveAttribute("rel", /noreferrer/);

    await page.locator("#practice-start").click();
    await page.clock.fastForward(3_000);
    await expect(page.locator("#practice-timer")).toHaveText("04:57");
  });
}

test("starting a video clip pauses the audio", async ({ page }) => {
  await installPlayableHost(page, 30);
  await installFakePlayer(page);
  await seedPlan(page, [
    {
      day: 2,
      count: 1,
      duration_minutes: 10,
      audio: [{ url: `${AUDIO_HOST}/long.wav`, name: "Long" }],
      clips: [{ video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro" }],
    },
  ]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

  await page.locator("#practice-audio-play").click();
  await expect(player(page)).toHaveAttribute("data-status", "playing");
  await page.locator("#practice-player-play").click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  await expect(player(page)).toHaveAttribute("data-status", "paused");
});

test("Loop restarts the interval at its end instead of finishing (#70)", async ({ page }) => {
  await installPlayableHost(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, audio: [ITEM] }]);
  await openPractice(page);

  await expect(page.locator("#practice-audio-loop")).toHaveAttribute("aria-pressed", "false");
  await page.locator("#practice-audio-loop").click();
  await expect(page.locator("#practice-audio-loop")).toHaveAttribute("aria-pressed", "true");

  await page.locator("#practice-audio-play").click();
  await expect(player(page)).toHaveAttribute("data-status", "playing");
  await page.waitForTimeout(2_500);
  await expect(player(page)).toHaveAttribute("data-status", "playing");
});

test("a stored loop flag starts the player looping (#70)", async ({ page }) => {
  await installPlayableHost(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, audio: [{ ...ITEM, loop: true }] }]);
  await openPractice(page);
  await expect(page.locator("#practice-audio-loop")).toHaveAttribute("aria-pressed", "true");
});

test("speed buttons set the playback rate of the audio element (#70)", async ({ page }) => {
  await installPlayableHost(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, audio: [ITEM] }]);
  await openPractice(page);

  await expect(page.locator("#practice-audio-speed-1")).toHaveAttribute("aria-pressed", "true");
  await page.locator("#practice-audio-speed-0_5").click();
  await expect(page.locator("#practice-audio-speed-0_5")).toHaveAttribute("aria-pressed", "true");
  await page.locator("#practice-audio-play").click();
  await expect(player(page)).toHaveAttribute("data-status", "playing");
});

test("a host without CORS still plays, with the progress bar instead of a waveform (#70)", async ({ page }) => {
  await installNoCorsHost(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, audio: [{ url: `${AUDIO_HOST}/track.wav` }] }]);
  await openPractice(page);

  await page.locator("#practice-audio-play").click();
  await expect(player(page)).toHaveAttribute("data-status", /playing|finished/);
  await page.waitForTimeout(500);
  await expect(page.locator("#practice-audio-progress")).toBeVisible();
  await expect(page.locator("#practice-audio-waveform")).toBeHidden();
});

test("a host with CORS shows the waveform once played (#70)", async ({ page }) => {
  await installPlayableHost(page, 2, { cors: true });
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, audio: [{ url: `${AUDIO_HOST}/track.wav` }] }]);
  await openPractice(page);

  await expect(page.locator("#practice-audio-waveform")).toBeHidden();
  await page.locator("#practice-audio-play").click();
  await expect(page.locator("#practice-audio-waveform")).toBeVisible({ timeout: 5_000 });
  await expect(page.locator("#practice-audio-progress")).toBeHidden();
});
