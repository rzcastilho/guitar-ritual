import { test, expect, type Page } from "@playwright/test";
import { openNewExercise, signInFresh } from "../support/exercises";
import { AUDIO_HOST, installPlayableHost } from "../support/audio";

// US2: clear, specific errors for invalid input (quickstart § 3, scenario 2).

type AudioValues = { url: string; start?: string; end?: string; name?: string };

async function submit(page: Page, values: AudioValues) {
  await page.locator("#audio_url").fill(values.url);
  await page.locator("#audio_start").fill(values.start ?? "");
  await page.locator("#audio_end").fill(values.end ?? "");
  await page.locator("#audio_name").fill(values.name ?? "");
  await page.locator("#add-audio").click();
}

test.beforeEach(async ({ page }) => {
  await installPlayableHost(page);
  await signInFresh(page);
  await openNewExercise(page);
});

test("a link without https shows its message beside the link field", async ({ page }) => {
  for (const url of ["www.site.com/track.mp3", "http://site.com/a.mp3"]) {
    await submit(page, { url });

    await expect(page.locator("#audio_url_error")).toBeVisible();
    await expect(page.locator("#audio_url")).toHaveAttribute("aria-invalid", "true");
    await expect(page.locator("#audio_url")).toHaveAttribute("aria-describedby", /audio_url_error/);
    await expect(page.locator(".audio-row")).toHaveCount(0);
  }
});

test("an end before the start shows its message beside the end field", async ({ page }) => {
  await submit(page, { url: `${AUDIO_HOST}/track.wav`, start: "1:30", end: "0:45" });

  await expect(page.locator("#audio_end_error")).toBeVisible();
  await expect(page.locator("#audio_start_error")).toHaveCount(0);
  await expect(page.locator("#audio_url_error")).toHaveCount(0);
  await expect(page.locator(".audio-row")).toHaveCount(0);
});

test("several problems show at once and the typed values are kept", async ({ page }) => {
  await submit(page, { url: "nope", start: "2:7x", name: "My loop" });

  await expect(page.locator("#audio_url_error")).toBeVisible();
  await expect(page.locator("#audio_start_error")).toBeVisible();
  await expect(page.locator("#audio_url")).toHaveValue("nope");
  await expect(page.locator("#audio_start")).toHaveValue("2:7x");
  await expect(page.locator("#audio_name")).toHaveValue("My loop");
  await expect(page.locator(".audio-row")).toHaveCount(0);
});

test("focus moves to the first invalid field", async ({ page }) => {
  await submit(page, { url: `${AUDIO_HOST}/track.wav`, end: "2:7x" });

  await expect(page.locator("#audio_end")).toBeFocused();
});

test("a refusal leaves the list unchanged and a valid add then clears the errors", async ({ page }) => {
  await submit(page, { url: `${AUDIO_HOST}/track.wav` });
  await expect(page.locator(".audio-row")).toHaveCount(1);

  await submit(page, { url: "http://site.com/a.mp3" });
  await expect(page.locator("#audio_url_error")).toBeVisible();
  await expect(page.locator(".audio-row")).toHaveCount(1);

  await submit(page, { url: `${AUDIO_HOST}/other.wav` });
  await expect(page.locator(".audio-row")).toHaveCount(2);
  await expect(page.locator("#audio_url_error")).toHaveCount(0);
});
