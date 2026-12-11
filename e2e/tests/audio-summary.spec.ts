import { test, expect, type Page } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { AUDIO_HOST, installPlayableHost } from "../support/audio";

// US5: audio counted in the library row and the editor summary (quickstart § 3, scenario 5); the
// summary is one count row per kind of material since #52.

async function addAudio(page: Page, url: string, name = "") {
  const before = await page.locator(".audio-row").count();
  await page.locator("#audio_url").fill(url);
  await page.locator("#audio_name").fill(name);
  await page.locator("#add-audio").click();
  await expect(page.locator(".audio-row")).toHaveCount(before + 1);
}

test("the summary and the library row count audio", async ({ page }) => {
  await installPlayableHost(page);
  await signInFresh(page);
  await openNewExercise(page);
  await fillExercise(page, { name: "Counted audio" });

  await expect(page.locator("#summary-audio-count")).toHaveText("0");

  await addAudio(page, `${AUDIO_HOST}/one.wav`, "One");
  await expect(page.locator("#summary-audio-count")).toHaveText("1");

  await addAudio(page, `${AUDIO_HOST}/two.wav`, "Two");
  await expect(page.locator("#summary-audio-count")).toHaveText("2");

  await saveExercise(page);
  await page.goto("/exercises");
  await expect(page.locator(".exercise-row-material").first()).toHaveText("2 áudios");
});

test.describe("pt-BR", () => {
  test.use({ locale: "pt-BR" });

  test("the audio row reads in Portuguese", async ({ page }) => {
    await installPlayableHost(page);
    await signInFresh(page);
    await openNewExercise(page);
    await fillExercise(page, { name: "Áudio contado" });

    await expect(page.locator("#summary-audio-row th")).toHaveText("Áudios (links)");
    await addAudio(page, `${AUDIO_HOST}/one.wav`);
    await expect(page.locator("#summary-audio-count")).toHaveText("1");
  });
});
