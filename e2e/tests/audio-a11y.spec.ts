import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { openNewExercise, signInFresh } from "../support/exercises";
import { AUDIO_HOST, installPlayableHost } from "../support/audio";
import { emulateScheme, type Scheme } from "../support/theme";
import { TUESDAY_NOON, openPractice, seedPlan } from "../support/practice";

// Accessibility of the audio section of the editor and the session (ui-audio.md § 2–3),
// in both themes, plus a keyboard-only walk through add, toggle, remove and play.

test.use({ timezoneId: "America/Sao_Paulo" });

const SCHEMES: Scheme[] = ["light", "dark"];

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const scheme of SCHEMES) {
  test(`axe: editor audio section in the ${scheme} theme`, async ({ page }) => {
    await emulateScheme(page, scheme);
    await installPlayableHost(page);
    await signInFresh(page);
    await openNewExercise(page);
    await page.locator("#audio_url").fill(`${AUDIO_HOST}/one.wav`);
    await page.locator("#audio_name").fill("One");
    await page.locator("#add-audio").click();
    await expect(page.locator(".audio-row")).toHaveCount(1);
    await expectNoViolations(page);

    // The error state is covered too: link problem tied to its field.
    await page.locator("#audio_url").fill("www.site.com/a.mp3");
    await page.locator("#add-audio").click();
    await expect(page.locator("#audio_url")).toHaveAttribute("aria-invalid", "true");
    await expectNoViolations(page);
  });

  test(`axe: session audio section in the ${scheme} theme`, async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await emulateScheme(page, scheme);
    await installPlayableHost(page);
    await signInFresh(page);
    await seedPlan(page, [
      {
        day: 2,
        count: 1,
        duration_minutes: 10,
        audio: [{ url: `${AUDIO_HOST}/one.wav`, name: "One" }, { url: `${AUDIO_HOST}/two.wav`, kind: "reference" }],
      },
    ]);
    await openPractice(page);
    await expect(page.locator("#practice-audio-player")).toHaveAttribute("data-status", "cued");
    await expectNoViolations(page);

    await page.locator("#practice-audio-play").click();
    await expect(page.locator("#practice-audio-player")).toHaveAttribute("data-status", "playing");
    await expectNoViolations(page);
  });
}

test("keyboard walk: add, toggle, remove in the editor", async ({ page }) => {
  await installPlayableHost(page);
  await signInFresh(page);
  await openNewExercise(page);

  await page.locator("#audio_url").focus();
  await page.keyboard.type(`${AUDIO_HOST}/one.wav`);
  await page.locator("#add-audio").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator(".audio-row")).toHaveCount(1);
  await expect(page.locator("#audio_url")).toBeFocused();

  const toggle = page.locator(".audio-row button[id^='audio-kind-']");
  const before = await toggle.textContent();
  await toggle.focus();
  await page.keyboard.press("Enter");
  await expect(toggle).not.toHaveText(before ?? "");

  await page.locator(".audio-remove").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator(".audio-row")).toHaveCount(0);
});

test("keyboard walk: select and play in the session", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await installPlayableHost(page);
  await signInFresh(page);
  await seedPlan(page, [
    {
      day: 2,
      count: 1,
      duration_minutes: 10,
      audio: [{ url: `${AUDIO_HOST}/one.wav`, name: "One" }, { url: `${AUDIO_HOST}/two.wav`, name: "Two" }],
    },
  ]);
  await openPractice(page);

  const second = page.locator("#practice-audio-list li").nth(1).locator("button");
  await second.focus();
  await expect(second).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(second).toHaveAttribute("aria-current", "true");
  await expect(page.locator("#practice-audio-player")).toHaveAttribute("data-status", "playing");

  await page.locator("#practice-audio-play").focus();
  await page.keyboard.press("Space");
  await expect(page.locator("#practice-audio-player")).toHaveAttribute("data-status", "paused");
  await page.keyboard.press("Space");
  await expect(page.locator("#practice-audio-player")).toHaveAttribute("data-status", "playing");
});
