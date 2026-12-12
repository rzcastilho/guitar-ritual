import { test, expect, type Page } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { AUDIO_HOST, installPlayableHost } from "../support/audio";

// US1: add audio to an exercise by link (quickstart § 3, scenario 1).

type AudioValues = { url: string; start?: string; end?: string; name?: string };

async function addAudio(page: Page, values: AudioValues) {
  const before = await page.locator(".audio-row").count();
  await page.locator("#audio_url").fill(values.url);
  await page.locator("#audio_start").fill(values.start ?? "");
  await page.locator("#audio_end").fill(values.end ?? "");
  await page.locator("#audio_name").fill(values.name ?? "");
  await page.locator("#add-audio").click();
  await expect(page.locator(".audio-row")).toHaveCount(before + 1);
}

test.beforeEach(async ({ page }) => {
  await installPlayableHost(page);
  await signInFresh(page);
  await openNewExercise(page);
});

test("a link with a start becomes a row named after its domain", async ({ page }) => {
  await addAudio(page, { url: `${AUDIO_HOST}/track.wav`, start: "0:30" });

  const row = page.locator(".audio-row").first();
  await expect(row.locator(".audio-name")).toHaveText("audio.fretmonk.test");
  await expect(row.locator(".audio-source")).toHaveText("audio.fretmonk.test");
  await expect(row.locator(".audio-interval")).toContainText("0:30");
  await expect(row.locator("button[id^='audio-kind-']")).toBeVisible();
  await expect(page.locator("#audio-empty")).toHaveCount(0);
  await expect(page.locator("#audio-status")).not.toBeEmpty();
});

test("after adding, the fields are empty and the link field has focus", async ({ page }) => {
  await addAudio(page, { url: `${AUDIO_HOST}/track.wav`, start: "0:10", end: "0:20", name: "Riff" });

  for (const id of ["audio_url", "audio_start", "audio_end", "audio_name"]) {
    await expect(page.locator(`#${id}`)).toHaveValue("");
  }
  await expect(page.locator("#audio_url")).toBeFocused();
});

test("start, end and name are shown and survive Save and reload in order", async ({ page }) => {
  await fillExercise(page, { name: "With audio" });
  await addAudio(page, { url: `${AUDIO_HOST}/track.wav`, start: "0:30" });
  await addAudio(page, { url: `${AUDIO_HOST}/other.wav`, start: "1:00", end: "2:30", name: "Slow groove" });

  const second = page.locator(".audio-row").nth(1);
  await expect(second.locator(".audio-name")).toHaveText("Slow groove");
  await expect(second.locator(".audio-interval")).toContainText("1:00–2:30");

  await saveExercise(page);
  await page.reload();

  await expect(page.locator(".audio-row")).toHaveCount(2);
  await expect(page.locator(".audio-row").nth(0).locator(".audio-name")).toHaveText("audio.fretmonk.test");
  await expect(page.locator(".audio-row").nth(0).locator(".audio-interval")).toContainText("0:30");
  await expect(page.locator(".audio-row").nth(1).locator(".audio-name")).toHaveText("Slow groove");
  await expect(page.locator(".audio-row").nth(1).locator(".audio-interval")).toContainText("1:00–2:30");
});

test("Enter in the link field adds the audio and does not save the exercise", async ({ page }) => {
  await fillExercise(page, { name: "Unsaved" });
  await page.locator("#audio_url").fill(`${AUDIO_HOST}/track.wav`);
  await page.locator("#audio_url").press("Enter");

  await expect(page.locator(".audio-row")).toHaveCount(1);
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toHaveCount(0);
});
