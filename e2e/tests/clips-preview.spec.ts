import { test, expect } from "@playwright/test";
import { countPlatformRequests, installBlockedPlayer, installFakePlayer } from "../support/clip_player";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip, LINK_FORMS } from "../support/clips";

// US4: preview in the editor (quickstart § 4). The platform player is a fake (research R-15).
// Since #52 there is no embedded player: a clip's thumbnail opens it on demand.

const thumb = (page: import("@playwright/test").Page, index: number) => page.locator(".clip-row button.clip-thumb").nth(index);

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("no player and no platform request until a thumbnail is pressed", async ({ page }) => {
  await installFakePlayer(page);
  const requests = countPlatformRequests(page);
  await openNewExercise(page);
  await addClip(page, { url: LINK_FORMS[0], start: "0:10", end: "1:00", name: "First" });
  await addClip(page, { url: LINK_FORMS[0], start: "0:20", end: "0:50", name: "Unsaved" });

  await expect(page.locator("#clip-preview")).toBeHidden();
  await expect(page.locator("#clip-preview-selector")).toHaveCount(0);
  expect(requests()).toBe(0);

  await thumb(page, 1).click();
  await expect(page.locator("#clip-preview")).toBeVisible();
  await expect(page.locator("#clip-preview-player-title")).toHaveText("Unsaved");
  await expect(page.locator("#clip-preview-player")).toHaveAttribute("data-status", "playing");
  await expect(thumb(page, 1)).toHaveAttribute("aria-expanded", "true");
  expect(requests()).toBe(1);
});

test("a thumbnail plays its clip; speed never dirties the form or the draft loop", async ({ page }) => {
  await installFakePlayer(page);
  await openNewExercise(page);
  await fillExercise(page, { name: "Preview me" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "A" });
  await addClip(page, { url: LINK_FORMS[0], end: "0:30", name: "B" });
  await saveExercise(page);

  const draftLoop = page.locator(".clip-row button[id^='clip-loop-']").nth(1);
  await draftLoop.click();
  await expect(draftLoop).toHaveAttribute("aria-pressed", "true");

  await thumb(page, 1).click();
  await expect(page.locator("#clip-preview-player-title")).toHaveText("B");
  // The row holds the loop setting: the preview has no second loop button.
  await expect(page.locator("#clip-preview-player-loop")).toHaveCount(0);

  await page.locator("#clip-preview-player-speed-0\\.5").click();
  await expect(page.locator("#clip-preview-player-speed-0\\.5")).toHaveAttribute("aria-pressed", "true");
  await expect(draftLoop).toHaveAttribute("aria-pressed", "true");

  await expect(page.locator("#clip-preview-player-open")).toHaveAttribute("href", /watch\?v=dQw4w9WgXcQ&t=0s/);
});

test("a second press closes the preview; removing the open clip closes it too", async ({ page }) => {
  await installFakePlayer(page);
  await openNewExercise(page);
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "A" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "B" });

  await thumb(page, 0).click();
  await expect(page.locator("#clip-preview")).toBeVisible();
  await thumb(page, 0).click();
  await expect(page.locator("#clip-preview")).toBeHidden();
  await expect(thumb(page, 0)).toHaveAttribute("aria-expanded", "false");

  await thumb(page, 1).click();
  await expect(page.locator("#clip-preview-player-title")).toHaveText("B");
  await page.locator(".clip-row").nth(1).locator(".clip-remove").click();
  await expect(page.locator("#clip-preview")).toBeHidden();
});

test("an unreachable platform shows the unavailable state and keeps the form usable", async ({ page }) => {
  await installBlockedPlayer(page);
  await openNewExercise(page);
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "A" });

  await thumb(page, 0).click();
  await expect(page.locator("#clip-preview-player-failure")).toBeVisible();
  await expect(page.locator("#clip-preview-player-open-youtube")).toBeVisible();
  await expect(page.locator("#save-exercise")).toBeEnabled();
  await expect(page.locator("#add-clip")).toBeEnabled();
});
