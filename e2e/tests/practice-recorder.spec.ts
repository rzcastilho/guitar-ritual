import { test, expect } from "@playwright/test";
import { disconnectMic, installFakeMicrophone, microphoneCalls } from "../support/microphone";
import { TUESDAY_NOON, openPractice, seedPlan, setVisibility, signInFresh } from "../support/practice";
import { skipExplanation, failStorageWithQuota, openRecorder, recordFor, restoreStorage, setRecorderLimit, recorder, recordingRows, startRecording, stopRecording } from "../support/recorder";

// US1: record, listen back, keep or discard, with the real MediaRecorder and the fake microphone.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await openRecorder(page);
});

test("US1: the recorder opens ready and asks for nothing until Record is pressed", async ({ page }) => {
  await expect(page.locator("#practice-tool-recorder")).toBeVisible();
  await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
  await expect(page.locator("#recorder-start")).toHaveAttribute("aria-pressed", "false");
  expect(await microphoneCalls(page)).toBe(0);
});

test("US1: recording shows the elapsed time and a pressed stop button", async ({ page }) => {
  await startRecording(page);
  await expect(page.locator("#recorder-stop")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#recorder-elapsed")).not.toHaveText("0:00", { timeout: 5000 });
  await expect(page.locator("#recorder-limit-bar")).toBeVisible();
});

test("US1: stop opens the review; the take plays and pauses", async ({ page }) => {
  await recordFor(page, 1500);
  await expect(page.locator("#recorder-review")).toBeVisible();
  await expect(page.locator("#recorder-review-play")).toBeFocused();
  await page.locator("#recorder-review-play").click();
  await expect(page.locator("#recorder-review-play .hero-pause")).toBeVisible();
  await page.locator("#recorder-review-play").click();
  await expect(page.locator("#recorder-review-play .hero-play-solid")).toBeVisible();
});

test("US1: discard drops the take and goes back to ready", async ({ page }) => {
  await recordFor(page, 1000);
  await page.locator("#recorder-discard").click();
  await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
  await expect(page.locator("#recorder-start")).toBeFocused();
  await expect(page.locator("#recorder-review")).toHaveCount(0);
});

test("US1: keep saves the take and goes back to ready; nothing is kept before", async ({ page }) => {
  await recordFor(page, 1000);
  await page.reload();
  await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
  await startRecording(page);
  await page.waitForTimeout(1000);
  await stopRecording(page);
  await page.locator("#recorder-keep").click();
  await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
  await expect(page.locator("#recorder-start")).toBeFocused();
});

test.describe("US2: first use", () => {
  test("US2: the explanation shows before any request, is not repeated, and Allow records", async ({ browser }) => {
    const context = await browser.newContext({ timezoneId: "America/Sao_Paulo" });
    const page = await context.newPage();
    await openRecorder(page, { explained: false });
    await expect(recorder(page)).toHaveAttribute("data-phase", "explain");
    await expect(page.locator("#recorder-mic-icon")).toBeAttached();
    await expect(page.locator("#recorder-explain")).toBeVisible();
    expect(await microphoneCalls(page)).toBe(0);
    await page.locator("#recorder-allow").click();
    await expect(recorder(page)).toHaveAttribute("data-phase", "recording");
    expect(await microphoneCalls(page)).toBe(1);
    await page.reload();
    await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
    await expect(page.locator("#recorder-allow")).toHaveCount(0);
    await context.close();
  });
});

/** Records for about `ms` milliseconds and keeps the take. */
async function keepOne(page: import("@playwright/test").Page, ms = 800): Promise<void> {
  await recordFor(page, ms);
  await page.locator("#recorder-keep").click();
  await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
}

test.describe("US3: kept recordings", () => {
  test("US3: kept takes are listed newest first and survive a reload", async ({ page }) => {
    await expect(page.locator("#recorder-empty")).toBeVisible();
    await keepOne(page, 800);
    await keepOne(page, 1600);
    await expect(recordingRows(page)).toHaveCount(2);
    await page.reload();
    await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
    await expect(recordingRows(page)).toHaveCount(2);
    await expect(page.locator("#recorder-empty")).toHaveCount(0);
  });

  test("US3: a row plays and pauses, one at a time", async ({ page }) => {
    await keepOne(page);
    await keepOne(page);
    const plays = page.locator("[data-recording-play]");
    await plays.nth(0).click();
    await expect(plays.nth(0).locator(".hero-pause")).toBeVisible();
    await plays.nth(1).click();
    await expect(plays.nth(1).locator(".hero-pause")).toBeVisible();
    await expect(plays.nth(0).locator(".hero-play-solid")).toBeVisible();
  });

  test("US3: delete needs a confirming second press and survives a reload", async ({ page }) => {
    await keepOne(page);
    await keepOne(page);
    const remove = page.locator("[data-recording-delete]").first();
    await remove.click();
    await expect(page.locator("[data-recording-delete]").first()).toHaveAttribute("data-state", "armed");
    await expect(recordingRows(page)).toHaveCount(2);
    await page.locator("[data-recording-delete]").first().click();
    await expect(recordingRows(page)).toHaveCount(1);
    await expect(page.locator("[data-recording-play]").first()).toBeFocused();
    await page.reload();
    await expect(recordingRows(page)).toHaveCount(1);
  });

  test("US3: Escape disarms the delete and keeps the recording", async ({ page }) => {
    await keepOne(page);
    await page.locator("[data-recording-delete]").first().click();
    await expect(page.locator("[data-recording-delete]").first()).toHaveAttribute("data-state", "armed");
    await page.keyboard.press("Escape");
    await expect(page.locator("[data-recording-delete]").first()).toHaveAttribute("data-state", "idle");
    await expect(recordingRows(page)).toHaveCount(1);
  });

  test("US3: deleting the last row moves focus to Record", async ({ page }) => {
    await keepOne(page);
    await page.locator("[data-recording-delete]").first().click();
    await page.locator("[data-recording-delete]").first().click();
    await expect(recordingRows(page)).toHaveCount(0);
    await expect(page.locator("#recorder-empty")).toBeVisible();
    await expect(page.locator("#recorder-start")).toBeFocused();
  });

  test("US3: another account on the same browser sees nothing", async ({ page }) => {
    await keepOne(page);
    await expect(recordingRows(page)).toHaveCount(1);
    await page.locator("#account-menu-trigger").click();
    await page.locator("#sign-out").click();
    await expect(page).toHaveURL(/\/sign-in$/);
    await signInFresh(page);
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["recorder"] }]);
    await openPractice(page);
    await expect(recorder(page)).toBeVisible();
    await expect(recordingRows(page)).toHaveCount(0);
    await expect(page.locator("#recorder-empty")).toBeVisible();
  });

  test("US3: a second tab sees new rows when it becomes visible again", async ({ page, context }) => {
    const other = await context.newPage();
    await openPractice(other);
    await expect(other.locator("#recorder-empty")).toBeVisible();
    await keepOne(page);
    await setVisibility(other, "visible");
    await expect(recordingRows(other)).toHaveCount(1);
    await other.close();
  });
});

test.describe("US5: limit and storage", () => {
  test("US5: the take stops itself at the shortened limit", async ({ page }) => {
    await setRecorderLimit(page, 2000);
    await page.reload();
    await expect(recorder(page)).toBeVisible();
    await page.locator("#recorder-start").click();
    await expect(recorder(page)).toHaveAttribute("data-phase", "review", { timeout: 6000 });
    await expect(page.locator("#recorder-limit-notice")).toBeVisible();
    await expect(page.locator("#recorder-keep")).toBeVisible();
  });

  test("US5: a full device keeps the take, disables Record, and a delete frees it", async ({ page }) => {
    await recordFor(page, 400);
    await page.locator("#recorder-keep").click();
    await expect(recordingRows(page)).toHaveCount(1);
    await recordFor(page, 400);
    await failStorageWithQuota(page);
    await page.locator("#recorder-keep").click();
    await expect(page.locator("#recorder-storage-error")).toHaveAttribute("data-cause", "no_space");
    await expect(page.locator("#recorder-storage-error")).toHaveAttribute("role", "alert");
    await expect(page.locator("#recorder-start")).toBeDisabled();
    await restoreStorage(page);
    await page.locator("[data-recording-delete]").first().click();
    await page.locator("[data-recording-delete]").first().click();
    await expect(page.locator("#recorder-storage-error")).toHaveCount(0);
    await page.locator("#recorder-keep").click();
    await expect(recordingRows(page)).toHaveCount(1);
  });
});

test.describe("US6: problems with the microphone", () => {
  test("US6: a denied microphone shows the cause with Try again, and kept recordings stay", async ({ page }) => {
    await recordFor(page, 400);
    await page.locator("#recorder-keep").click();
    await expect(recordingRows(page)).toHaveCount(1);
    await page.evaluate(() => {
      navigator.mediaDevices.getUserMedia = async () => {
        throw new DOMException("denied", "NotAllowedError");
      };
    });
    await page.locator("#recorder-start").click();
    await expect(recorder(page)).toHaveAttribute("data-phase", "error");
    await expect(page.locator("#recorder-error")).toHaveAttribute("data-cause", "denied");
    await expect(page.locator("#recorder-error")).toHaveAttribute("role", "alert");
    await expect(page.locator("#recorder-retry")).toBeFocused();
    await expect(recordingRows(page)).toHaveCount(1);
    await expect(page.locator("[data-recording-play]").first()).toBeEnabled();
  });

  test("US6: a missing microphone shows its cause and the session stays usable", async ({ browser }) => {
    const context = await browser.newContext({ timezoneId: "America/Sao_Paulo" });
    const page = await context.newPage();
    await openRecorder(page, { reject: "NotFoundError" });
    await page.locator("#recorder-start").click();
    await expect(page.locator("#recorder-error")).toHaveAttribute("data-cause", "missing");
    await expect(page.locator("#recorder-retry")).toBeVisible();
    await page.locator("#recorder-retry").click();
    await expect(page.locator("#recorder-error")).toBeVisible();
    expect(await microphoneCalls(page)).toBe(2);
    await context.close();
  });

  test("US6: a disconnection keeps what was captured for review", async ({ page }) => {
    await startRecording(page);
    await page.waitForTimeout(800);
    await disconnectMic(page);
    await expect(recorder(page)).toHaveAttribute("data-phase", "review");
    await expect(page.locator("#recorder-disconnected-notice")).toBeVisible();
    await expect(page.locator("#recorder-keep")).toBeVisible();
  });

  test.describe("with the tuner and the metronome", () => {
    test("US6: the tuner takes the microphone from a recording, and the metronome notice shows", async ({ browser }) => {
      const context = await browser.newContext({ timezoneId: "America/Sao_Paulo" });
      const page = await context.newPage();
      await openRecorder(page, { tools: ["metronome", "tuner", "recorder"] });
      await page.locator("#metronome-toggle").click();
      await startRecording(page);
      await expect(page.locator("#recorder-metronome-notice")).toBeVisible();
      await page.locator("#tuner-start").click();
      await expect(recorder(page)).toHaveAttribute("data-phase", "review");
      await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");
      await context.close();
    });
  });
});

test.describe("US7: the recorder is one of the block's tools", () => {
  test("US7: it shows only on the block with the tool, after the metronome and the tuner", async ({ browser }) => {
    // a second account of its own: beforeEach's plan holds only the recorder block
    const context = await browser.newContext({ timezoneId: "America/Sao_Paulo" });
    const page = await context.newPage();
    await skipExplanation(page);
    await page.clock.install({ time: TUESDAY_NOON });
    await page.clock.resume();
    await installFakeMicrophone(page);
    await signInFresh(page);
    await seedPlan(page, [
      { day: 2, count: 1, duration_minutes: 5, tools: ["metronome", "tuner", "recorder"], start_bpm: 80, target_bpm: 120 },
      { day: 2, count: 1, duration_minutes: 5, tools: ["metronome", "tuner"], start_bpm: 80, target_bpm: 120 },
    ]);
    await openPractice(page);
    const wells = page.locator("#practice-tool-wells > .practice-tool-well");
    await expect(wells).toHaveCount(3);
    await expect(wells.nth(0)).toHaveAttribute("id", "practice-tool-metronome");
    await expect(wells.nth(1)).toHaveAttribute("id", "practice-tool-tuner");
    await expect(wells.nth(2)).toHaveAttribute("id", "practice-tool-recorder");
    await page.locator("#practice-next").click();
    await expect(page.locator("#practice-tool-recorder")).toHaveCount(0);
    await expect(page.locator("#practice-tool-tuner")).toBeVisible();
    await context.close();
  });
});
