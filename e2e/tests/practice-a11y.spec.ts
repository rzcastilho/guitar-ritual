import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import { emulateScheme } from "../support/theme";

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

for (const scheme of ["dark", "light"] as const) {
  for (const width of [320, 1440]) {
    test(`016 SC-007: axe AA and 44 px targets in the ${scheme} theme at ${width} px`, async ({ page }) => {
      await emulateScheme(page, scheme);
      await page.setViewportSize({ width, height: 900 });
      await page.clock.install({ time: TUESDAY_NOON });
      await signInFresh(page);
      await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5, tools: ["metronome"] }]);
      await openPractice(page);
      await expect(page.locator("#metronome")).toBeVisible();
      await expectNoViolations(page);

      const targets = page.locator(
        "#practice-engine button, #practice-engine a[href], #practice-engine [role=tab], #practice-engine .metronome-signature-option",
      );
      const visible = (await targets.all()).length;
      expect(visible).toBeGreaterThan(0);
      for (const target of await targets.all()) {
        if (!(await target.isVisible())) continue;
        const box = await target.boundingBox();
        expect(box?.height ?? 0, await target.evaluate((node) => node.id || node.className)).toBeGreaterThanOrEqual(44);
      }
    });
  }
}

test("016 SC-005: the running timer is silent and the status text does not change", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }]);
  await openPractice(page);
  await expect(page.locator("#practice-timer")).toHaveAttribute("aria-live", "off");
  await page.locator("#practice-start").click();
  await expect(page.locator("#practice-pause")).toBeVisible();
  await page.clock.runFor(2_000);
  // Records every text the live region receives from here on; the clock must never be one of them.
  await page.evaluate(() => {
    const region = document.getElementById("practice-status")!;
    const seen: string[] = [];
    (window as unknown as { __statusTexts: string[] }).__statusTexts = seen;
    new MutationObserver(() => seen.push(region.textContent ?? "")).observe(region, {
      childList: true,
      characterData: true,
      subtree: true,
    });
  });
  await page.clock.runFor(30_000);
  await expect(page.locator("#practice-timer")).toHaveAttribute("aria-live", "off");
  const texts = await page.evaluate(() => (window as unknown as { __statusTexts: string[] }).__statusTexts);
  for (const text of texts) expect(text).not.toMatch(/\d{2}:\d{2}/);
});

test("reduced motion: the session still works and nothing transitions", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"] }]);
  await openPractice(page);
  await expect(page.locator("#practice-start")).toBeVisible();

  const durations = await page.evaluate(() =>
    [...document.querySelectorAll("#practice-engine, #practice-engine *")].map((node) => {
      const style = getComputedStyle(node);
      return { node: node.id || node.className.toString(), duration: style.transitionDuration };
    }),
  );
  for (const { node, duration } of durations) {
    for (const part of duration.split(",")) {
      expect(parseFloat(part), `${node} transition-duration`).toBeLessThanOrEqual(0.01);
    }
  }

  const marks = await page.evaluate(() =>
    [...document.querySelectorAll(".metronome-mark")].map((node) => getComputedStyle(node).transitionDuration),
  );
  expect(marks.length).toBeGreaterThan(0);
  for (const duration of marks) expect(duration.split(",").every((part) => parseFloat(part) === 0)).toBe(true);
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
