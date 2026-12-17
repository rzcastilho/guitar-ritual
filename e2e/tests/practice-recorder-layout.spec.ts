import { test, expect, type Page } from "@playwright/test";
import { expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";
import { openRecorder, recordFor, recorder, startRecording } from "../support/recorder";

// Layout of the recorder well (044): no horizontal overflow, a stable well height across phases, the
// design tokens only, and no pulse under reduced motion, at 320 and 1440.

test.use({ timezoneId: "America/Sao_Paulo" });

const height = async (page: Page) => Math.round((await recorder(page).boundingBox())!.height);

for (const width of [320, 1440]) {
  test(`at ${width}: targets, no overflow, the well keeps its height from ready to review`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await openRecorder(page);
    await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);
    const atReady = await height(page);

    await startRecording(page);
    await expectNoPageHScroll(page);
    expect(Math.abs((await height(page)) - atReady)).toBeLessThanOrEqual(2);

    await page.locator("#recorder-stop").click();
    await expect(recorder(page)).toHaveAttribute("data-phase", "review");
    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);
    expect(Math.abs((await height(page)) - atReady)).toBeLessThanOrEqual(2);

    await page.locator("#recorder-keep").click();
    await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);
  });
}

test("the explanation phase keeps the well height too", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 900 });
  await openRecorder(page, { explained: false });
  await expect(recorder(page)).toHaveAttribute("data-phase", "explain");
  await expectNoPageHScroll(page);
  const atExplain = await height(page);
  await page.locator("#recorder-allow").click();
  await expect(recorder(page)).toHaveAttribute("data-phase", "recording");
  expect(Math.abs((await height(page)) - atExplain)).toBeLessThanOrEqual(2);
});

test("the recorder uses tokens only: the recording indicator takes the status colour", async ({ page }) => {
  await openRecorder(page);
  await recordFor(page, 400);
  await page.locator("#recorder-keep").click();
  // The review has no indicator; it comes back with the record button once the take is stored.
  await expect(page.locator("#recorder-start")).toBeVisible();
  const untokened = await page.evaluate(() => {
    const probe = document.createElement("div");
    probe.style.backgroundColor = "var(--fm-color-status-recording)";
    document.body.append(probe);
    const token = getComputedStyle(probe).backgroundColor;
    probe.remove();
    const dot = document.querySelector("#recorder-indicator")!;
    return getComputedStyle(dot).backgroundColor === token ? [] : [getComputedStyle(dot).backgroundColor];
  });
  expect(untokened).toEqual([]);
});

test("reduced motion: the recording indicator does not pulse", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await openRecorder(page);
  await startRecording(page);
  const animation = await page.locator("#recorder-indicator").evaluate((e) => getComputedStyle(e).animationName);
  expect(animation).toBe("none");
});

test("with motion allowed, the recording indicator pulses", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "no-preference" });
  await openRecorder(page);
  await startRecording(page);
  const animation = await page.locator("#recorder-indicator").evaluate((e) => getComputedStyle(e).animationName);
  expect(animation).not.toBe("none");
});
