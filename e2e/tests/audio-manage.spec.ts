import { test, expect, type Page } from "@playwright/test";
import { createExercise, fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { AUDIO_HOST, installPlayableHost } from "../support/audio";

// US3: choose the type and manage the list (quickstart § 3, scenario 3).

async function addAudio(page: Page, url: string, name?: string) {
  const before = await page.locator(".audio-row").count();
  await page.locator("#audio_url").fill(url);
  if (name) await page.locator("#audio_name").fill(name);
  await page.locator("#add-audio").click();
  await expect(page.locator(".audio-row")).toHaveCount(before + 1);
}

const kindButton = (page: Page, index: number) => page.locator(".audio-row").nth(index).locator("button[id^='audio-kind-']");

test.beforeEach(async ({ page }) => {
  await installPlayableHost(page);
  await signInFresh(page);
  await openNewExercise(page);
});

test("the type toggle survives Save and reload, per item", async ({ page }) => {
  await fillExercise(page, { name: "Toggle" });
  await addAudio(page, `${AUDIO_HOST}/one.wav`, "One");
  await addAudio(page, `${AUDIO_HOST}/two.wav`, "Two");

  const initial = await kindButton(page, 0).textContent();
  await kindButton(page, 0).click();
  await expect(kindButton(page, 0)).not.toHaveText(initial ?? "");
  await expect(kindButton(page, 1)).toHaveText(initial ?? "");
  await expect(page.locator("#audio-status")).not.toBeEmpty();

  await saveExercise(page);
  const changed = await kindButton(page, 0).textContent();
  await page.reload();

  await expect(page.locator(".audio-row")).toHaveCount(2);
  await expect(kindButton(page, 0)).toHaveText(changed ?? "");
  await expect(kindButton(page, 1)).toHaveText(initial ?? "");
});

test("removing an item moves focus to the next remove button, then the link field", async ({ page }) => {
  await addAudio(page, `${AUDIO_HOST}/one.wav`, "One");
  await addAudio(page, `${AUDIO_HOST}/two.wav`, "Two");

  await page.locator(".audio-row").first().locator(".audio-remove").click();
  await expect(page.locator(".audio-row")).toHaveCount(1);
  await expect(page.locator(".audio-row .audio-name")).toHaveText("Two");
  await expect(page.locator(".audio-row .audio-remove")).toBeFocused();

  await page.locator(".audio-row .audio-remove").click();
  await expect(page.locator(".audio-row")).toHaveCount(0);
  await expect(page.locator("#audio-empty")).toBeVisible();
  await expect(page.locator("#audio_url")).toBeFocused();
});

test("toggling and removing audio are unsaved changes; typing in the fields is not", async ({ page }) => {
  await createExercise(page, { name: "Guarded" });
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();

  await page.locator("#audio_url").fill(`${AUDIO_HOST}/draft.wav`);
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  await page.goBack();
  await expect(page.locator(".phx-connected")).toBeVisible();

  await addAudio(page, `${AUDIO_HOST}/one.wav`);
  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();

  await kindButton(page, 0).click();
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
  await page.locator("#unsaved-stay").click();

  await page.locator(".audio-row").first().locator(".audio-remove").click();
  await expect(page.locator(".audio-row")).toHaveCount(0);
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
});

test("the 20th item disables Add and shows the limit; removing one re-enables it", async ({ page }) => {
  for (let n = 1; n <= 20; n++) await addAudio(page, `${AUDIO_HOST}/t${n}.wav`);

  await expect(page.locator("#add-audio")).toBeDisabled();
  await expect(page.locator("#audio-limit")).toBeVisible();

  await page.locator(".audio-row").first().locator(".audio-remove").click();
  await expect(page.locator(".audio-row")).toHaveCount(19);
  await expect(page.locator("#add-audio")).toBeEnabled();
  await expect(page.locator("#audio-limit")).toHaveCount(0);
});

test("the loop chip survives Save and reload, per item, and is an unsaved change (#70)", async ({ page }) => {
  await fillExercise(page, { name: "Looping" });
  await addAudio(page, `${AUDIO_HOST}/one.wav`, "One");
  await addAudio(page, `${AUDIO_HOST}/two.wav`, "Two");
  await saveExercise(page);

  const loop = (index: number) => page.locator(".audio-row").nth(index).locator("button[id^='audio-loop-']");
  await expect(loop(0)).toHaveAttribute("aria-pressed", "false");
  await loop(0).click();
  await expect(loop(0)).toHaveAttribute("aria-pressed", "true");
  await expect(loop(1)).toHaveAttribute("aria-pressed", "false");
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
  await page.locator("#unsaved-stay").click();

  await saveExercise(page);
  await page.reload();
  await expect(loop(0)).toHaveAttribute("aria-pressed", "true");
  await expect(loop(1)).toHaveAttribute("aria-pressed", "false");
});

test("the row's play button opens a preview player that plays the draft item (#70)", async ({ page }) => {
  const requests: string[] = [];
  page.on("request", (request) => {
    if (request.url().startsWith(AUDIO_HOST)) requests.push(request.url());
  });
  await addAudio(page, `${AUDIO_HOST}/one.wav`, "One");
  await page.waitForTimeout(300);
  expect(requests).toEqual([]);

  const open = page.locator(".audio-row").first().locator("button[id^='audio-preview-open-']");
  await expect(page.locator("#audio-preview")).toBeHidden();
  await open.click();
  await expect(page.locator("#audio-preview")).toBeVisible();
  await expect(open).toHaveAttribute("aria-expanded", "true");
  await expect(page.locator("#audio-preview-player-title")).toHaveText("One");
  await expect(page.locator("#audio-preview-player-player")).toHaveAttribute("data-status", /playing|finished/);
  await expect(page.locator("#audio-preview-player-loop")).toHaveCount(0);

  await open.click();
  await expect(page.locator("#audio-preview")).toBeHidden();
});
