import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { emulateScheme, type Scheme } from "../support/theme";

// 017 Principle V: the landing page is accessible in both themes, with and without JavaScript
// (contracts/ui-landing.md § 8).

const TAGS = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"];

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(TAGS).withRules(["color-contrast"]).analyze();
  expect(results.violations).toEqual([]);
}

test.describe("with JavaScript", () => {
  for (const scheme of ["dark", "light"] as Scheme[]) {
    test(`axe finds no violations in ${scheme}`, async ({ page }) => {
      await emulateScheme(page, scheme);
      await page.setViewportSize({ width: 1440, height: 900 });
      await page.goto("/");
      await expect(page.locator("#landing-demo-toggle")).toBeVisible();
      await expectNoViolations(page);
    });
  }

  test("Tab reaches every link and button with a visible focus indicator", async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto("/");
    await expect(page.locator("#landing-demo-toggle")).toBeVisible();

    const expected = await page.locator("a[href]:visible, button:visible, summary:visible").count();

    const reached = new Set<string>();
    for (let i = 0; i < expected + 5; i++) {
      await page.keyboard.press("Tab");
      const info = await page.evaluate(() => {
        const el = document.activeElement as HTMLElement | null;
        if (!el || el === document.body) return null;
        const style = getComputedStyle(el);
        const visible = (style.outlineStyle !== "none" && parseFloat(style.outlineWidth) > 0) || style.boxShadow !== "none";
        const nodes = Array.from(document.querySelectorAll("a[href], button, summary"));
        return { index: nodes.indexOf(el), visible };
      });
      if (info && info.index >= 0) {
        expect(info.visible, `focus indicator on element #${info.index}`).toBe(true);
        reached.add(String(info.index));
      }
    }
    expect(reached.size).toBeGreaterThanOrEqual(expected);
  });

  test("the demo is exposed as one image", async ({ page }) => {
    await page.goto("/");
    const demo = page.locator("#landing-demo");
    await expect(demo).toHaveAttribute("role", "img");
    await expect(demo).toHaveAttribute("aria-label", /.+/);
    await expect(page.locator("#landing-demo .landing-demo-frame")).toHaveAttribute("aria-hidden", "true");
    await expect(page.locator("#landing-demo .landing-demo-frame")).toHaveAttribute("inert", "");
    await expect(page.locator("#landing-demo").getByRole("img")).toHaveCount(0);
  });

  test("exactly one primary button is in view at each scroll position", async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto("/");
    const height = await page.evaluate(() => document.documentElement.scrollHeight);

    for (let y = 0; y <= height; y += 450) {
      await page.evaluate((top) => window.scrollTo(0, top), y);
      const inView = () => page.evaluate(() => {
        const bar = document.querySelector("#landing-top-bar")?.getBoundingClientRect().bottom ?? 0;
        return Array.from(document.querySelectorAll<HTMLElement>(".primary-button")).filter((el) => {
          if (el.hidden || el.getClientRects().length === 0) return false;
          const r = el.getBoundingClientRect();
          // a button inside the bar is in view; any other must clear the bar to count
          const clear = el.closest("#landing-top-bar") ? r.bottom > 0 : r.top >= bar;
          return clear && r.top < window.innerHeight && r.right > 0 && r.left < window.innerWidth;
        }).length;
      });
      // the sticky button follows the scroll position through an observer, so allow it a moment
      await expect.poll(inView, { message: `primary buttons in view at y=${y}` }).toBe(1);
    }
  });
});

// axe itself needs scripting, so its pass runs with the app bundle held back: the markup and
// styles are then exactly what the page offers without JavaScript.
for (const scheme of ["dark", "light"] as Scheme[]) {
  test(`axe finds no violations in ${scheme} with the app bundle held back`, async ({ browser, baseURL }) => {
    const context = await browser.newContext({ baseURL, colorScheme: scheme, ignoreHTTPSErrors: true });
    const page = await context.newPage();
    await page.route(/\/assets\/(?:js\/)?app[^/]*\.js(\?.*)?$/, (route) => route.abort());
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto("/");
    await expectNoViolations(page);
    await context.close();
  });
}

test.describe("without JavaScript", () => {
  test.use({ javaScriptEnabled: false });

  test("the toggle and Start free are absent while the questions still open and close", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("#landing-demo-toggle")).toBeHidden();
    await expect(page.locator("#landing-start-free")).toBeHidden();

    const question = page.locator("details.landing-question").first();
    await question.locator("summary").click();
    await expect(question).toHaveAttribute("open", "");
    await question.locator("summary").click();
    await expect(question).not.toHaveAttribute("open", "");
  });
});
