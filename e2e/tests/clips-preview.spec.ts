import { test, expect } from "@playwright/test";
import { countPlatformRequests, installBlockedPlayer, installFakePlayer } from "../support/clip_player";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip, LINK_FORMS } from "../support/clips";

// US4: preview in the editor (quickstart § 4). The platform player is a fake (research R-15).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("no platform request until the first play; selector lists the draft clips", async ({ page }) => {
  await installFakePlayer(page);
  const requests = countPlatformRequests(page);
  await openNewExercise(page);
  await addClip(page, { url: LINK_FORMS[0], start: "0:10", end: "1:00", name: "First" });
  await addClip(page, { url: LINK_FORMS[0], start: "0:20", end: "0:50", name: "Unsaved" });

  await expect(page.locator("#clip-preview")).toBeVisible();
  const picks = page.locator("#clip-preview-selector button");
  await expect(picks).toHaveCount(2);
  await expect(picks.first()).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#clip-preview-player-title")).toHaveText("First");
  expect(requests()).toBe(0);

  await page.locator("#clip-preview-player-play").click();
  await expect(page.locator("#clip-preview-player")).toHaveAttribute("data-status", "playing");
  expect(requests()).toBe(1);
});

test("picking a clip plays it; loop and speed never dirty the form or the draft loop", async ({ page }) => {
  await installFakePlayer(page);
  await openNewExercise(page);
  await fillExercise(page, { name: "Preview me" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "A" });
  await addClip(page, { url: LINK_FORMS[0], end: "0:30", name: "B" });
  await saveExercise(page);

  const draftLoop = page.locator(".clip-row button[id^='clip-loop-']").nth(1);
  await draftLoop.click();
  await expect(draftLoop).toHaveAttribute("aria-pressed", "true");

  await page.locator("#clip-preview-selector button").nth(1).click();
  await expect(page.locator("#clip-preview-player-title")).toHaveText("B");
  await expect(page.locator("#clip-preview-player-loop")).toHaveAttribute("aria-pressed", "true");

  await page.locator("#clip-preview-player-loop").click();
  await page.locator("#clip-preview-player-speed-0\\.5").click();
  await expect(page.locator("#clip-preview-player-speed-0\\.5")).toHaveAttribute("aria-pressed", "true");
  await expect(draftLoop).toHaveAttribute("aria-pressed", "true");

  await expect(page.locator("#clip-preview-player-open")).toHaveAttribute("href", /watch\?v=dQw4w9WgXcQ&t=0s/);
});

test("removing the selected clip selects the first remaining; the last hides the preview", async ({ page }) => {
  await installFakePlayer(page);
  await openNewExercise(page);
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "A" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "B" });

  await page.locator("#clip-preview-selector button").nth(1).click();
  await page.locator(".clip-row").nth(1).locator(".clip-remove").click();
  await expect(page.locator("#clip-preview-selector button")).toHaveCount(1);
  await expect(page.locator("#clip-preview-player-title")).toHaveText("A");

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(page.locator("#clip-preview")).toBeHidden();
});

test("an unreachable platform shows the unavailable state and keeps the form usable", async ({ page }) => {
  await installBlockedPlayer(page);
  await openNewExercise(page);
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "A" });

  await page.locator("#clip-preview-player-play").click();
  await expect(page.locator("#clip-preview-player-failure")).toBeVisible();
  await expect(page.locator("#clip-preview-player-open-youtube")).toBeVisible();
  await expect(page.locator("#save-exercise")).toBeEnabled();
  await expect(page.locator("#add-clip")).toBeEnabled();
});
