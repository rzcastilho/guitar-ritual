import { test, expect, type Page } from "@playwright/test";
import { microphoneCalls } from "../support/microphone";
import { TUESDAY, openPractice, sessionsOn } from "../support/practice";
import { openRecorder, recordFor, recorder, recordingRows, startRecording } from "../support/recorder";

// Feature 068, US4 (AC3, AC4): kept takes above the Free limit stay playable and removable, and a
// full list refuses a new take before the microphone opens. The limit is read from the page.

test.use({ timezoneId: "America/Sao_Paulo" });

async function setTier(page: Page, tier: "free" | "pro") {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/tier", { form: { tier, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

async function keepTake(page: Page) {
  await recordFor(page, 1000);
  await page.locator("#recorder-keep").click();
  await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
}

async function deleteFirstRecording(page: Page) {
  const remove = page.locator("[data-recording-delete]").first();
  await remove.click();
  await expect(remove).toHaveAttribute("data-state", "armed");
  await remove.click();
}

test("Free: with a take kept, Record shows the notice before the microphone opens; a delete lets it record", async ({ page }) => {
  await openRecorder(page);
  await setTier(page, "free");
  await openPractice(page);
  const limit = Number(await page.locator("#practice-engine").getAttribute("data-max-kept-takes"));
  expect(limit).toBeGreaterThanOrEqual(1);

  // The list fills up to the limit: each of those takes is kept.
  for (let kept = 0; kept < limit; kept += 1) await keepTake(page);
  await expect(recordingRows(page)).toHaveCount(limit);

  const calls = await microphoneCalls(page);
  await page.locator("#recorder-start").click();
  const notice = page.locator("#recorder-kept-limit-notice");
  await expect(notice).toBeVisible();
  await expect(notice).toHaveAttribute("role", "alert");
  await expect(notice).toContainText(String(limit));
  await expect(notice).toBeFocused();
  await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
  expect(await microphoneCalls(page)).toBe(calls);
  await expect(recordingRows(page)).toHaveCount(limit);

  await deleteFirstRecording(page);
  await expect(recordingRows(page)).toHaveCount(limit - 1);
  await expect(notice).toHaveCount(0);

  await startRecording(page);
  expect(await microphoneCalls(page)).toBe(calls + 1);
});

test("Pro: no attribute and no notice, however many takes are kept", async ({ page }) => {
  await openRecorder(page);
  await setTier(page, "pro");
  await openPractice(page);
  await expect(page.locator("#practice-engine")).not.toHaveAttribute("data-max-kept-takes", /.*/);

  await keepTake(page);
  await keepTake(page);
  await page.locator("#recorder-start").click();
  await expect(recorder(page)).toHaveAttribute("data-phase", "recording");
  await expect(page.locator("#recorder-kept-limit-notice")).toHaveCount(0);
});

test("a Pro account's four takes all stay playable after the move to Free, and none can be added", async ({ page }) => {
  const KEPT = 4;
  await openRecorder(page);
  await setTier(page, "pro");
  await openPractice(page);
  for (let kept = 0; kept < KEPT; kept += 1) await keepTake(page);

  await setTier(page, "free");
  await openPractice(page);
  await expect(recordingRows(page)).toHaveCount(KEPT);

  const play = page.locator("[data-recording-play]").first();
  await play.click();
  await expect(play.locator(".hero-pause")).toBeVisible();
  await play.click();

  await page.locator("#recorder-start").click();
  await expect(page.locator("#recorder-kept-limit-notice")).toBeVisible();
  await expect(recordingRows(page)).toHaveCount(KEPT);

  // Removing takes works at any count; recording returns once the list is below the limit.
  const limit = Number(await page.locator("#practice-engine").getAttribute("data-max-kept-takes"));
  for (let left = KEPT; left >= limit; left -= 1) await deleteFirstRecording(page);
  await expect(recordingRows(page)).toHaveCount(limit - 1);
  await startRecording(page);
});

// Feature 068, US6 (AC3, AC4): the tier is read once, when Practice opens. A session that started
// on Pro finishes as it began, and only the next mount shows the Free limit.
test("a tier change mid-session leaves the session alone; the next mount shows the Free notice", async ({ page }) => {
  await openRecorder(page);
  await setTier(page, "pro");
  await openPractice(page);
  await expect(page.locator("#practice-engine")).not.toHaveAttribute("data-max-kept-takes", /.*/);

  await page.locator("#practice-start").click();
  await keepTake(page);
  await expect(recordingRows(page)).toHaveCount(1);

  // The tier turns Free while the session is open: the device and the page do not notice.
  await setTier(page, "free");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await expect(page.locator("#practice-engine")).not.toHaveAttribute("data-max-kept-takes", /.*/);
  await keepTake(page);
  await expect(recordingRows(page)).toHaveCount(2);
  await expect(page.locator("#recorder-kept-limit-notice")).toHaveCount(0);

  // The next mount reads Free: both takes stay, and a third is refused before the microphone opens.
  await openPractice(page);
  const limit = Number(await page.locator("#practice-engine").getAttribute("data-max-kept-takes"));
  expect(limit).toBeGreaterThanOrEqual(1);
  await expect(recordingRows(page)).toHaveCount(2);
  const calls = await microphoneCalls(page);
  await page.locator("#recorder-start").click();
  await expect(page.locator("#recorder-kept-limit-notice")).toBeVisible();
  expect(await microphoneCalls(page)).toBe(calls);

  // The session still finishes and records its facts.
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
});
