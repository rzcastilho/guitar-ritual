import { test, expect } from "@playwright/test";
import { openRecorder, recordFor } from "../support/recorder";

// US4 / SC-003: nothing recorded leaves the device: no request and no LiveView socket frame carries it.

test.use({ timezoneId: "America/Sao_Paulo" });

test("US4: no request or socket frame carries recorder data during record, keep, play and delete", async ({ page }) => {
  await openRecorder(page);

  const requests: { url: string; method: string; size: number }[] = [];
  const frames: string[] = [];
  page.on("request", (request) => {
    requests.push({ url: request.url(), method: request.method(), size: request.postDataBuffer()?.length ?? 0 });
  });
  page.on("websocket", (socket) => {
    socket.on("framesent", (frame) => frames.push(String(frame.payload)));
  });

  await expect(page.locator("#recorder-device-notice")).toBeVisible();
  await expect(page.locator("#recorder-empty")).toBeVisible();

  await recordFor(page, 1200);
  await expect(page.locator("#recorder-device-notice")).toBeVisible();
  await page.locator("#recorder-review-play").click();
  await page.locator("#recorder-keep").click();
  await expect(page.locator("#recorder-recordings > li")).toHaveCount(1);
  await page.locator("[data-recording-play]").first().click();
  await page.locator("[data-recording-delete]").first().click();
  await page.locator("[data-recording-delete]").first().click();
  await expect(page.locator("#recorder-recordings")).toHaveCount(0);
  await expect(page.locator("#recorder-empty")).toBeVisible();
  await expect(page.locator("#recorder-device-notice")).toBeVisible();

  const recorderData = /audio\/(webm|ogg|mp4)|blob:|fretmonk-recordings|recorder:|recording[-_]/i;
  // a blob: URL is the in-page playback source; it never reaches the network
  for (const request of requests.filter((r) => !r.url.startsWith("blob:"))) {
    expect(request.url, request.url).not.toMatch(recorderData);
    if (request.method !== "GET") expect(request.size, request.url).toBeLessThan(10_000);
  }
  for (const frame of frames) expect(frame).not.toMatch(recorderData);
});
