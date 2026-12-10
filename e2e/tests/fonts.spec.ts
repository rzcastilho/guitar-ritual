import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { FOUNDATION_SCREENS } from "../support/screens";

// 010 US1-3..6, SC-006 (contracts/static-assets.md § 3).
const FAMILIES = ['600 16px "Space Grotesk"', "400 16px Inter", '400 16px "JetBrains Mono"'];

async function openScreen(page: Page, screen: (typeof FOUNDATION_SCREENS)[number]) {
  if (screen.path !== "/") await signIn(page);
  await page.goto(screen.path);
  await page.locator("h1").first().waitFor();
}

for (const screen of FOUNDATION_SCREENS) {
  test(`${screen.name} loads every font from the app origin only`, async ({ page, baseURL }) => {
    const origin = new URL(baseURL!).origin;
    const foreign: string[] = [];
    await page.route("**/*", (route) => {
      if (new URL(route.request().url()).origin === origin) return route.continue();
      foreign.push(route.request().url());
      return route.abort();
    });

    await openScreen(page, screen);
    const checks = await page.evaluate(async (families) => {
      await Promise.all(families.map((f) => document.fonts.load(f, "Aa")));
      await document.fonts.ready;
      return families.map((f) => document.fonts.check(f));
    }, FAMILIES);

    expect(checks).toEqual([true, true, true]);
    expect(foreign.filter((url) => /font|woff|gstatic|googleapis/i.test(url))).toEqual([]);
  });
}

test("diacritics and flat/sharp signs render in-family", async ({ page }) => {
  await signIn(page);
  await page.goto("/plan");
  const widths = await page.evaluate(async () => {
    const sample = "Exercício ação Técnica ♭3 F♯";
    const measure = (stack: string, weight: number) => {
      const probe = document.createElement("span");
      probe.style.cssText = `position:absolute;white-space:nowrap;font:${weight} 24px ${stack}`;
      probe.textContent = sample;
      document.body.append(probe);
      const width = probe.getBoundingClientRect().width;
      probe.remove();
      return width;
    };
    const result: Record<string, [number, number]> = {};
    for (const [family, weight] of [["Space Grotesk", 600], ["Inter", 400], ["JetBrains Mono", 400]] as const) {
      await document.fonts.load(`${weight} 24px "${family}"`, sample);
      result[family] = [measure(`"${family}", monospace`, weight), measure(`"${family}", serif`, weight)];
    }
    return result;
  });
  for (const [family, [mono, serif]] of Object.entries(widths)) {
    expect(mono, `${family} fell back to a generic family`).toBeCloseTo(serif, 1);
  }
});

test("text stays visible with the stack fallbacks when fonts fail to load", async ({ page }) => {
  await signIn(page);
  await page.route("**/fonts/**", (route) => route.abort());
  await page.goto("/plan");
  const styles = await page.evaluate(() => {
    const family = (selector: string) => {
      const el = document.querySelector(selector);
      return el ? getComputedStyle(el).fontFamily : null;
    };
    return { h1: family("h1"), body: family("body"), visible: getComputedStyle(document.querySelector("h1")!).visibility };
  });
  expect(styles.visible).toBe("visible");
  expect(styles.h1).toBe("\"Space Grotesk\", sans-serif");
  expect(styles.body).toBe("Inter, system-ui, sans-serif");
  await expect(page.locator("h1").first()).toBeVisible();
});

test("families in use and tabular numerals", async ({ page }) => {
  await signIn(page);
  await page.goto("/plan");
  const used = await page.evaluate(() => {
    const style = (selector: string) => {
      const el = document.querySelector(selector);
      return el ? getComputedStyle(el) : null;
    };
    return {
      h1: style("h1")?.fontFamily,
      body: style("main p")?.fontFamily,
      numeral: style(".fm-numeral")?.fontFamily,
      numeralVariant: style(".fm-numeral")?.fontVariantNumeric,
      mono: style("code, kbd, pre, samp, .fm-mono")?.fontFamily,
    };
  });
  expect(used.h1).toMatch(/^"?Space Grotesk/);
  expect(used.body).toMatch(/^"?Inter/);
  if (used.numeral) {
    expect(used.numeral).toMatch(/^"?Space Grotesk/);
    expect(used.numeralVariant).toContain("tabular-nums");
  }
  if (used.mono) expect(used.mono).toMatch(/^"?JetBrains Mono/);
});
