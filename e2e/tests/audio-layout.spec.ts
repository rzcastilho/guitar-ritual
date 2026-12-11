import { test, expect } from "@playwright/test";
import { openNewExercise, signInFresh } from "../support/exercises";
import { AUDIO_HOST, installPlayableHost } from "../support/audio";
import { expectLayoutSound } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";
import { TUESDAY_NOON, openPractice, seedPlan } from "../support/practice";

// Layout of the audio section at 320 and 1440 points: no horizontal overflow, boxes that do not
// overlap and touch targets of at least 44 points (ui-audio.md § 1–3).

test.use({ timezoneId: "America/Sao_Paulo" });

const LONG = "A very long audio name that has to wrap inside a narrow phone screen without any overflow";

for (const width of [320, 1440]) {
  test(`editor audio section at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await installPlayableHost(page);
    await signInFresh(page);
    await openNewExercise(page);
    await page.locator("#audio_url").fill(`${AUDIO_HOST}/one.wav`);
    await page.locator("#audio_name").fill(LONG);
    await page.locator("#add-audio").click();
    await expect(page.locator(".audio-row")).toHaveCount(1);

    await expectLayoutSound(page);
    await expectTargetsLargeEnough(page);
  });

  test(`session audio section at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await page.clock.install({ time: TUESDAY_NOON });
    // The first item starts at 1:00: the file must be longer than that to play.
    await installPlayableHost(page, 200);
    await signInFresh(page);
    await seedPlan(page, [
      {
        day: 2,
        count: 1,
        duration_minutes: 10,
        audio: [
          { url: `${AUDIO_HOST}/one.wav`, name: LONG, start: 60, end: 150 },
          { url: `${AUDIO_HOST}/two.wav`, kind: "reference" },
        ],
      },
    ]);
    await openPractice(page);
    await expect(page.locator("#practice-audio-list li")).toHaveCount(2);

    await expectLayoutSound(page);
    await expectTargetsLargeEnough(page);

    await page.locator("#practice-audio-play").click();
    await expect(page.locator("#practice-audio-player")).toHaveAttribute("data-status", "playing");
    await expectLayoutSound(page);
  });
}
