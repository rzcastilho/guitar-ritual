import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { openRecorder, recordFor, recorder, startRecording } from "../support/recorder";

// Accessibility of the recorder well (044): axe clean in each phase, a pressed toggle, one polite
// live region, focus that follows the actions, and Escape disarming a delete.

test.use({ timezoneId: "America/Sao_Paulo" });

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const width of [320, 1440]) {
  test(`axe: explanation, ready, recording, review and error at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await openRecorder(page, { explained: false });
    await expect(recorder(page)).toHaveAttribute("data-phase", "explain");
    await expectNoViolations(page);

    await page.locator("#recorder-allow").click();
    await expect(recorder(page)).toHaveAttribute("data-phase", "recording");
    await expectNoViolations(page);

    await page.locator("#recorder-stop").click();
    await expect(recorder(page)).toHaveAttribute("data-phase", "review");
    await expectNoViolations(page);

    await page.locator("#recorder-keep").click();
    await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
    await expectNoViolations(page);

    await page.evaluate(() => {
      navigator.mediaDevices.getUserMedia = async () => {
        throw new DOMException("denied", "NotAllowedError");
      };
    });
    await page.locator("#recorder-start").click();
    await expect(recorder(page)).toHaveAttribute("data-phase", "error");
    await expectNoViolations(page);
  });
}

test.describe("with the recorder ready", () => {
  test.beforeEach(async ({ page }) => {
    await openRecorder(page);
    await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
  });

  test("Record and Stop are toggles: aria-pressed follows the recording", async ({ page }) => {
    await expect(page.locator("#recorder-start")).toHaveAttribute("aria-pressed", "false");
    await startRecording(page);
    await expect(page.locator("#recorder-stop")).toHaveAttribute("aria-pressed", "true");
  });

  test("the recorder announces through one polite live region", async ({ page }) => {
    const status = page.locator("#recorder-status");
    await expect(status).toHaveAttribute("role", "status");
    await expect(status).toHaveAttribute("aria-live", "polite");
    await expect(page.locator("#recorder [aria-live]")).toHaveCount(1);
    await startRecording(page);
    await expect(page.locator("#recorder [aria-live]")).toHaveCount(1);
  });

  test("focus follows the actions: stop to review play, keep and discard to Record", async ({ page }) => {
    await recordFor(page, 600);
    await expect(page.locator("#recorder-review-play")).toBeFocused();
    await page.locator("#recorder-discard").click();
    await expect(page.locator("#recorder-start")).toBeFocused();
    await recordFor(page, 600);
    await page.locator("#recorder-keep").click();
    await expect(page.locator("#recorder-start")).toBeFocused();
  });

  test("focus follows the actions: an error moves to Try again, a delete to the next play", async ({ page }) => {
    await recordFor(page, 600);
    await page.locator("#recorder-keep").click();
    await recordFor(page, 600);
    await page.locator("#recorder-keep").click();
    await page.locator("[data-recording-delete]").first().click();
    await page.locator("[data-recording-delete]").first().click();
    await expect(page.locator("[data-recording-play]").first()).toBeFocused();

    await page.evaluate(() => {
      navigator.mediaDevices.getUserMedia = async () => {
        throw new DOMException("denied", "NotAllowedError");
      };
    });
    await page.locator("#recorder-start").click();
    await expect(page.locator("#recorder-retry")).toBeFocused();
  });

  test("every control is at least 44 points", async ({ page }) => {
    await recordFor(page, 600);
    await page.locator("#recorder-keep").click();
    const small = await page.evaluate(() =>
      Array.from(document.querySelectorAll("#recorder button"))
        .map((b) => ({ id: b.id || b.className, rect: b.getBoundingClientRect() }))
        .filter(({ rect }) => rect.width > 0 && (rect.width < 43.5 || rect.height < 43.5))
        .map(({ id, rect }) => `${id} ${Math.round(rect.width)}x${Math.round(rect.height)}`),
    );
    expect(small).toEqual([]);
  });

  test("Escape disarms a delete", async ({ page }) => {
    await recordFor(page, 600);
    await page.locator("#recorder-keep").click();
    await page.locator("[data-recording-delete]").first().click();
    await expect(page.locator("[data-recording-delete]").first()).toHaveAttribute("data-state", "armed");
    await page.keyboard.press("Escape");
    await expect(page.locator("[data-recording-delete]").first()).toHaveAttribute("data-state", "idle");
  });
});
