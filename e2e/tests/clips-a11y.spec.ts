import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip, fillClip, LINK_FORMS } from "../support/clips";
import { expectTargetsLargeEnough } from "../support/targets";

// Accessibility of the clip section (contracts/ui-clips.md § 5, FR-017, SC-008).

const VIEWPORTS = [
  { name: "320 px", width: 320, height: 800 },
  { name: "1920 px", width: 1920, height: 1080 },
];

const link = (id: string) => `https://youtu.be/${id}`;

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const viewport of VIEWPORTS) {
  test.describe(`axe at ${viewport.name}`, () => {
    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width: viewport.width, height: viewport.height });
      await signInFresh(page);
      await openNewExercise(page);
    });

    test("no clips", async ({ page }) => {
      await expect(page.locator("#clips-empty")).toBeVisible();
      await expectNoViolations(page);
    });

    test("available, unavailable and unknown clips", async ({ page }) => {
      await addClip(page, { url: link("dQw4w9WgXcQ"), end: "1:00", name: "Fine" });
      await addClip(page, { url: link("unavail0001"), end: "1:00", name: "Private" });
      await addClip(page, { url: link("brokenx0001"), end: "1:00", name: "Unknown" });
      await expect(page.locator(".clip-row[data-status='unavailable']")).toHaveCount(1);
      await expectNoViolations(page);
    });

    test("clip errors shown", async ({ page }) => {
      await fillClip(page, { url: "nope", start: "2:7x", end: "" });
      await page.locator("#add-clip").click();
      await expect(page.locator("#clip_url_error")).toBeVisible();
      await expectNoViolations(page);
    });

    test("20-clip limit", async ({ page }) => {
      test.setTimeout(120_000);
      for (let i = 0; i < 20; i++) await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
      await expect(page.locator("#clips-limit-notice")).toBeVisible();
      await expectNoViolations(page);
    });

    test("library with counts", async ({ page }) => {
      await fillExercise(page, { name: "Counted" });
      await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
      await saveExercise(page);
      await page.goto("/exercises");
      await expect(page.locator(".exercise-row-material").first()).toBeVisible();
      await expectNoViolations(page);
    });
  });
}

test.describe("interaction", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await openNewExercise(page);
  });

  test("keyboard only: add with Enter, toggle loop with Space, remove with Enter", async ({ page }) => {
    await page.locator("#clip_url").focus();
    await page.keyboard.type(LINK_FORMS[0]);
    await page.keyboard.press("Tab");
    await page.keyboard.type("0:10");
    await page.keyboard.press("Tab");
    await page.keyboard.type("1:00");
    await page.keyboard.press("Tab");
    await page.keyboard.type("Keyboard clip");
    await page.keyboard.press("Enter");

    await expect(page.locator(".clip-row")).toHaveCount(1);
    await expect(page.locator("#clip_url")).toBeFocused();

    const loop = page.locator(".clip-row button[id^='clip-loop-']");
    await loop.focus();
    await expect(loop).toHaveAttribute("aria-pressed", "false");
    await page.keyboard.press("Space");
    await expect(loop).toHaveAttribute("aria-pressed", "true");

    const remove = page.locator(".clip-row .clip-remove");
    await remove.focus();
    await page.keyboard.press("Enter");
    await expect(page.locator(".clip-row")).toHaveCount(0);
    await expect(page.locator("#clip_url")).toBeFocused();
  });

  test("every control is at least 44 x 44 px", async ({ page }) => {
    await addClip(page, { url: link("unavail0001"), end: "1:00" });
    await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
    await expectTargetsLargeEnough(page);
  });

  test("Unavailable is readable as text with forced colors", async ({ page }) => {
    await page.emulateMedia({ forcedColors: "active" });
    await addClip(page, { url: link("unavail0001"), end: "1:00" });
    const mark = page.locator(".clip-unavailable");
    await expect(mark).toBeVisible();
    await expect(mark).toContainText(/\S/);
    expect(await mark.evaluate((el) => getComputedStyle(el).visibility)).toBe("visible");
  });
});
