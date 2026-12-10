import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// Accessibility of the metronome and the tempo log of Practice (008, FR-023, SC-007), in both shipped languages.

test.use({ timezoneId: "America/Sao_Paulo" });

const VIEWPORTS = [320, 1920];
const LANGUAGES = ["pt-BR", "en"] as const;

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

async function setUp(page: Page, language = "en") {
  await page.clock.install({ time: TUESDAY_NOON });
  await useLanguage(page, language);
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 100, target_bpm: 120 }]);
  await openPractice(page);
  await expect(page.locator("#metronome")).toBeVisible();
}

for (const language of LANGUAGES) {
  for (const width of VIEWPORTS) {
    test(`axe: metronome at ${width} px in ${language}`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await setUp(page, language);
      await expectNoViolations(page);

      await page.locator("#metronome-toggle").click();
      await page.locator("#tempo-log-add").click();
      await page.clock.runFor(1100);
      await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);
      await expectNoViolations(page);
    });
  }
}

test("keyboard alone: tempo, signature, toggle, log and delete", async ({ page }) => {
  await setUp(page);

  await page.locator("#metronome-step-p5").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "105");

  await page.locator("#metronome-signature-3-4").focus();
  await page.keyboard.press("Space");
  await expect(page.locator("#metronome-signature-3-4")).toBeChecked();

  await page.locator("#metronome-toggle").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#metronome-toggle")).toHaveText("Parar metrônomo");

  await page.locator("#tempo-log-add").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);

  await page.locator("#tempo-log-list li button").first().focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(0);
  await expect(page.locator("#tempo-log-add")).toBeFocused();
});

test("controls are at least 44 px", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  await setUp(page);
  await page.locator("#tempo-log-add").click();
      await page.clock.runFor(1100);
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);

  // The tempo log redraws once the entry is saved; measure every control in one pass so a
  // redraw cannot swap the buttons between counting and measuring.
  const boxes = await page.evaluate(() =>
    Array.from(document.querySelectorAll<HTMLElement>("#metronome button, #tempo-log button"))
      .filter((b) => b.checkVisibility())
      .map((b) => ({ id: b.id, width: b.getBoundingClientRect().width, height: b.getBoundingClientRect().height })),
  );
  expect(boxes.length).toBeGreaterThan(0);
  for (const box of boxes) {
    expect(box.height, box.id).toBeGreaterThanOrEqual(44);
    expect(box.width, box.id).toBeGreaterThanOrEqual(44);
  }
});

test("reduced motion: the metronome still runs", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await setUp(page);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#metronome-toggle")).toHaveText("Parar metrônomo");
  await expect(page.locator("#metronome-indicator li")).toHaveCount(4);
});
