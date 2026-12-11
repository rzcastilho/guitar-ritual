import { test, expect, type Page } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { AUDIO_HOST, installPlayableHost } from "../support/audio";

// US5: audio counted in the library row and the editor summary (quickstart § 3, scenario 5).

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

  await expect(page.locator("#summary-instructions-only")).toBeVisible();

  await addAudio(page, `${AUDIO_HOST}/one.wav`, "One");
  await expect(page.locator("#summary-material-line")).toHaveText("1 áudio");
  await expect(page.locator("#summary-audio tr")).toHaveCount(1);

  await addAudio(page, `${AUDIO_HOST}/two.wav`, "Two");
  await expect(page.locator("#summary-material-line")).toHaveText("2 áudios");
  await expect(page.locator("#summary-audio tr")).toHaveCount(2);

  await saveExercise(page);
  await page.goto("/exercises");
  await expect(page.locator(".exercise-row-material").first()).toHaveText("2 áudios");
});

test.describe("pt-BR", () => {
  test.use({ locale: "pt-BR" });

  test("the plural reads in Portuguese", async ({ page }) => {
    await installPlayableHost(page);
    await signInFresh(page);
    await openNewExercise(page);
    await fillExercise(page, { name: "Áudio contado" });

    await addAudio(page, `${AUDIO_HOST}/one.wav`);
    await expect(page.locator("#summary-material-line")).toHaveText("1 áudio");
    await addAudio(page, `${AUDIO_HOST}/two.wav`);
    await expect(page.locator("#summary-material-line")).toHaveText("2 áudios");
  });
});
