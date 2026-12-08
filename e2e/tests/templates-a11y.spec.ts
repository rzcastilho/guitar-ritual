import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { createPlanBoard } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";
import { loadTemplates, openLibrary, template } from "../support/templates";

// Accessibility of the template screens: list, read-only view, Customize and the Plan library
// (FR-013 of the template feature), in both shipped languages.

const LANGUAGES = ["pt-BR", "en"];
const VIEWPORTS = [320, 1920];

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

const uniqueId = () => `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;

async function openTemplate(page: Page, id: string) {
  await page.locator("#exercise-search").fill(id);
  await expect(page.locator("#exercises li", { hasText: id })).toHaveCount(1);
  await page.locator("#exercises li", { hasText: id }).locator("a").first().click();
  await expect(page.locator("#template-view")).toBeVisible();
}

for (const language of LANGUAGES) {
  for (const width of VIEWPORTS) {
    test(`axe and targets on the template screens at ${width} px in ${language}`, async ({ page, request }) => {
      const id = uniqueId();
      await loadTemplates(request, [template(`a11y-${id}`, `Acessível ${id}`)]);
      await page.setViewportSize({ width, height: 900 });
      await useLanguage(page, language);
      await signInFresh(page);

      await openLibrary(page);
      await page.locator("#exercises-count").waitFor();
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);

      await openTemplate(page, id);
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);

      await page.locator("#template-customize").click();
      await expect(page.locator("#exercise-form")).toBeVisible();
      await expect(page.locator(".phx-connected")).toBeVisible();
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);

      await createPlanBoard(page);
      await expect(page.locator("#library-items li", { hasText: id })).toBeVisible();
      await expectNoViolations(page);
      await expectTargetsLargeEnough(page);
    });
  }
}

test("the template view is keyboard operable with a visible focus", async ({ page, request }) => {
  const id = uniqueId();
  await loadTemplates(request, [template(`kbd-${id}`, `Teclado ${id}`)]);
  await signInFresh(page);
  await openLibrary(page);
  await page.locator("#exercise-search").fill(id);
  await expect(page.locator("#exercises li", { hasText: id })).toHaveCount(1);
  await page.locator("#exercises li", { hasText: id }).locator("a").first().focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#template-view")).toBeVisible();

  const customize = page.locator("#template-customize");
  await customize.focus();
  await expect(customize).toBeFocused();
  const outline = await customize.evaluate((el) => {
    const s = getComputedStyle(el);
    return { width: parseFloat(s.outlineWidth), style: s.outlineStyle, shadow: s.boxShadow };
  });
  expect(outline.style !== "none" && outline.width > 0 ? true : outline.shadow !== "none").toBe(true);

  await page.keyboard.press("Enter");
  await expect(page.locator("#exercise-form")).toBeVisible();
});
