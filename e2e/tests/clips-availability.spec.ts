import { test, expect } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip } from "../support/clips";

// US4: unavailable videos stay in the list (quickstart § 3).
// The e2e oEmbed fake answers 401 for unavail0001, 404 for missing0001, 500 for
// brokenx0001 and takes 5 s for slowvid0001.

const link = (id: string) => `https://youtu.be/${id}`;

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewExercise(page);
});

test("an unavailable video is added at once, marked, openable and removable", async ({ page, context }) => {
  await fillExercise(page, { name: "With a private video" });
  await addClip(page, { url: link("unavail0001"), end: "1:00", name: "Private" });

  const row = page.locator(".clip-row");
  await expect(row).toHaveAttribute("data-status", "unavailable");
  await expect(row.locator(".clip-unavailable")).toBeVisible();
  await expect(row.locator(".clip-unavailable")).toContainText(/\S/);

  const open = row.locator("a[id^='clip-open-']");
  await expect(open).toHaveAttribute("href", "https://www.youtube.com/watch?v=unavail0001");
  await expect(open).toHaveAttribute("target", "_blank");
  await expect(open).toHaveAttribute("rel", /noopener/);

  // Opening the video leaves the editor and its draft intact.
  const popup = context.waitForEvent("page");
  await open.click();
  (await popup).close().catch(() => {});
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator(".clip-row")).toHaveCount(1);

  await saveExercise(page);
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator(".clip-row")).toHaveCount(1);

  await page.locator(".clip-remove").click();
  await expect(page.locator(".clip-row")).toHaveCount(0);
  await expect(page.locator("#clips-empty")).toBeVisible();
});

test("a removed video (404) is marked the same way", async ({ page }) => {
  await addClip(page, { url: link("missing0001"), end: "0:30" });
  await expect(page.locator(".clip-row")).toHaveAttribute("data-status", "unavailable");
  await expect(page.locator(".clip-unavailable")).toBeVisible();
});

test("a slow platform adds at once and settles on unknown within 3 s", async ({ page }) => {
  const started = Date.now();
  await addClip(page, { url: link("slowvid0001"), end: "1:00" });
  expect(Date.now() - started).toBeLessThan(3_000);

  const row = page.locator(".clip-row");
  await expect(row).toHaveAttribute("data-status", "unknown");
  await expect(page.locator(".clip-unavailable")).toHaveCount(0);
  // The thumbnail frame is always there; its placeholder shows when the image cannot load.
  await expect(row.locator(".clip-thumb")).toBeVisible();
});

test("a platform error is unknown, never unavailable", async ({ page }) => {
  await addClip(page, { url: link("brokenx0001"), end: "1:00" });
  await expect(page.locator(".clip-row")).toHaveAttribute("data-status", "unknown");
  await expect(page.locator(".clip-unavailable")).toHaveCount(0);
});
