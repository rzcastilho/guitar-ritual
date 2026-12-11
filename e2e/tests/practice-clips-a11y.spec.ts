import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { installFakePlayer } from "../support/clip_player";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// Accessibility of the clip section of Practice (007, FR-014, SC-006), in both shipped languages.

test.use({ timezoneId: "America/Sao_Paulo" });

const VIEWPORTS = [320, 1280, 1920];
const LANGUAGES = ["pt-BR", "en"] as const;

const CLIPS = [
  { video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: true },
  { video_id: "abcdefghijk", start: 10, end: 70, name: "Verse", loop: false },
];

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

/** Forces the document language the client catalog reads, before the app starts. */
async function useLanguage(page: Page, language: string) {
  await page.addInitScript((lang) => {
    const force = () => {
      if (document.documentElement.lang !== lang) document.documentElement.lang = lang;
    };
    force();
    new MutationObserver(force).observe(document.documentElement, { attributes: true, attributeFilter: ["lang"] });
  }, language);
}

for (const language of LANGUAGES) {
  for (const width of VIEWPORTS) {
    test(`axe: clip section at ${width} px in ${language}`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await page.clock.install({ time: TUESDAY_NOON });
      await useLanguage(page, language);
      await installFakePlayer(page);
      await signInFresh(page);
      await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: CLIPS }]);
      await openPractice(page);
      await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");
      await expectNoViolations(page);

      await page.locator("#practice-player-play").click();
      await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
      await expectNoViolations(page);
    });
  }
}

test("keyboard alone: pick a clip and play it", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await installFakePlayer(page);
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: CLIPS }]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

  await page.locator("#practice-clips button").nth(1).focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
  await expect(page.locator("#practice-player-title")).toHaveText("Verse");
});

test("controls are at least 44 px", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  await page.clock.install({ time: TUESDAY_NOON });
  await installFakePlayer(page);
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: CLIPS }]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

  // The speed options are the pill segmented control, 36 by design (02 § 2.3, 04 § 4.2).
  const controls = page.locator("#practice-material button:visible, #practice-material a:visible");
  expect(await controls.count()).toBeGreaterThan(0);
  for (const control of await controls.all()) {
    if (await control.evaluate((e) => !!e.closest(".segmented-pill"))) continue;
    const box = await control.boundingBox();
    expect(box?.height ?? 0).toBeGreaterThanOrEqual(44);
  }
});

test("20 clips at 320 px do not scroll horizontally", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  await page.clock.install({ time: TUESDAY_NOON });
  await installFakePlayer(page);
  await signInFresh(page);
  const clips = Array.from({ length: 20 }, (_, i) => ({
    video_id: "dQw4w9WgXcQ",
    start: i * 10,
    end: i * 10 + 30,
    name: `Clip number ${i + 1} with a rather long descriptive name`,
    loop: false,
  }));
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips }]);
  await openPractice(page);
  await expect(page.locator("#practice-clips li")).toHaveCount(20);

  const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(overflow).toBeLessThanOrEqual(0);
});

test("reduced motion: clips still play", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.clock.install({ time: TUESDAY_NOON });
  await installFakePlayer(page);
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: CLIPS }]);
  await openPractice(page);
  await page.locator("#practice-player-play").click();
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "playing");
});
