import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// Accessibility of the Practice screen in every view (Principle V, FR-020).

test.use({ timezoneId: "America/Sao_Paulo" });

const VIEWPORTS = [
  { name: "320 px", width: 320, height: 800 },
  { name: "1280 px", width: 1280, height: 900 },
];

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const viewport of VIEWPORTS) {
  test.describe(`axe at ${viewport.name}`, () => {
    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width: viewport.width, height: viewport.height });
      await page.clock.install({ time: TUESDAY_NOON });
      await signInFresh(page);
    });

    test("session, at zero and summary", async ({ page }) => {
      await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5, tools: ["metronome"] }]);
      await openPractice(page);
      await expectNoViolations(page);

      await page.locator("#practice-start").click();
      await page.clock.runFor(5 * 60_000 + 1_000);
      await expect(page.locator("#practice-zero")).toBeVisible();
      await expectNoViolations(page);

      await page.locator("#practice-zero-complete").click();
      await page.locator("#practice-complete").click();
      await expect(page.locator("#practice-summary")).toBeVisible();
      await expectNoViolations(page);
    });

    test("rest picker and offline note", async ({ page, context }) => {
      await seedPlan(page, [{ day: 3, count: 1, duration_minutes: 5 }]);
      await openPractice(page, "rest");
      await expectNoViolations(page);

      await context.setOffline(true);
      await page.locator("#practice-rest-day-3").click();
      await expect(page.locator("#practice-rest-offline")).toBeVisible();
      await expectNoViolations(page);
    });

    test("no-plan state", async ({ page }) => {
      await page.goto("/practice");
      await expect(page.locator("#practice-no-plan")).toBeVisible();
      await expectNoViolations(page);
    });
  });
}

test("keyboard alone: start, pause and complete a block", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }]);
  await openPractice(page);

  await page.locator("#practice-start").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#practice-pause")).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page.locator("#practice-start")).toBeFocused();
  await page.locator("#practice-complete").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#practice-block-count")).toBeVisible();
});

test("touch targets are at least 44 px", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 3, count: 1, duration_minutes: 5 }]);
  await openPractice(page, "rest");
  for (const button of await page.locator("#practice-rest-days button").all()) {
    const box = await button.boundingBox();
    expect(box?.height ?? 0).toBeGreaterThanOrEqual(44);
  }
});

test("reduced motion: the session still works", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }]);
  await openPractice(page);
  await expect(page.locator("#practice-start")).toBeVisible();
});

test("XSS-shaped instructions and notes are shown literally", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  const payload = "<img src=x onerror=window.__xss=1>";
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, instructions: payload, notes: payload }]);
  await openPractice(page);
  await expect(page.locator("#practice-instructions")).toHaveText(payload);
  await expect(page.locator("#practice-notes")).toHaveText(payload);
  expect(await page.evaluate(() => (window as unknown as { __xss?: number }).__xss)).toBeUndefined();
});
