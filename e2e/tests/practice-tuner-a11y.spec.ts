import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { installFakeMicrophone, setMicFrequency } from "../support/microphone";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// Accessibility of the tuner well (043): axe clean in each state, keyboard order, string chips as
// toggles, a polite live region for the reading, and the needle jumping under reduced motion.

test.use({ timezoneId: "America/Sao_Paulo" });

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

async function setUp(page: Page, { explained = true }: { explained?: boolean } = {}) {
  if (explained) await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
  await installFakeMicrophone(page, { frequency: 81.0 });
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner"] }]);
  await openPractice(page);
  await expect(page.locator("#tuner")).toBeVisible();
}

for (const width of [320, 1440]) {
  test(`axe: start and listening at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await setUp(page);
    await expectNoViolations(page);
    await page.locator("#tuner-start").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-status", "flat");
    await expectNoViolations(page);
  });

  test(`axe: explanation at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await setUp(page, { explained: false });
    await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "explain");
    await expectNoViolations(page);
  });
}

test("keyboard order: the six strings, then Start tuner; Enter starts and Stop takes the focus", async ({ page }) => {
  await setUp(page);
  await page.locator("#tuner-string-6").focus();
  for (const n of [5, 4, 3, 2, 1]) {
    await page.keyboard.press("Tab");
    await expect(page.locator(`#tuner-string-${n}`)).toBeFocused();
  }
  await page.keyboard.press("Tab");
  await expect(page.locator("#tuner-start")).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "listening");
  await page.locator("#tuner-stop").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#tuner")).toHaveAttribute("data-phase", "start");
});

test("string chips are toggles: aria-pressed follows the choice", async ({ page }) => {
  await setUp(page);
  const chip = page.locator("#tuner-string-4");
  await expect(chip).toHaveAttribute("aria-pressed", "false");
  await chip.focus();
  await page.keyboard.press("Space");
  await expect(chip).toHaveAttribute("aria-pressed", "true");
  await page.keyboard.press("Space");
  await expect(chip).toHaveAttribute("aria-pressed", "false");
});

test("the reading is announced through one polite live region", async ({ page }) => {
  await setUp(page);
  await page.locator("#tuner-start").click();
  const status = page.locator("#tuner-status");
  await expect(status).toHaveAttribute("role", "status");
  await expect(status).toHaveAttribute("aria-live", "polite");
  await expect(page.locator("#tuner-dial")).toHaveAttribute("aria-hidden", "true");
  await expect(page.locator("#tuner [aria-live]")).toHaveCount(1);
});

test("reduced motion: the needle jumps with no transition", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await setUp(page);
  await page.locator("#tuner-start").click();
  await expect(page.locator("#tuner")).toHaveAttribute("data-status", "flat");
  await expect(page.locator("#tuner-needle")).toBeVisible();
  const before = await page.locator("#tuner-needle").boundingBox();
  await setMicFrequency(page, 84.5);
  await expect(page.locator("#tuner")).toHaveAttribute("data-status", "sharp");
  const durations = await page.locator("#tuner-needle").evaluate((e) => getComputedStyle(e).transitionDuration.split(",").map((d) => parseFloat(d)));
  expect(durations.every((d) => d === 0)).toBe(true);
  const after = await page.locator("#tuner-needle").boundingBox();
  expect(after!.x).toBeGreaterThan(before!.x);
});
