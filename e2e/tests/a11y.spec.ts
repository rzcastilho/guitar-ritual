import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import AxeBuilder from "@axe-core/playwright";
import { SCREENS, FOUNDATION_SCREENS, isGated, isServed } from "../support/screens";

for (const path of SCREENS) {
  test(`axe finds no violations on ${path}`, async ({ page, request }) => {
    test.skip(!(await isServed(request, path)), "screen not served yet");
    if (isGated(path)) await signIn(page);
    await page.goto(path);
    const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
    expect(results.violations).toEqual([]);
    await expect(page.locator("h1")).toHaveCount(1);
    expect((await page.title()).trim().length).toBeGreaterThan(0);
  });
}

test("titles are distinct across screens", async ({ page, request }) => {
  const seen = new Map<string, string>();
  let signedIn = false;
  for (const path of SCREENS) {
    if (!(await isServed(request, path))) continue;
    if (isGated(path) && !signedIn) {
      await signIn(page);
      signedIn = true;
    }
    await page.goto(path);
    const title = await page.title();
    expect(seen.get(title), `${path} shares its title with ${seen.get(title)}`).toBeUndefined();
    seen.set(title, path);
  }
});

// 010 US4-7 / SC-002: zero axe violations, including color-contrast, on the five screens at 1440 and 320.
for (const width of [1440, 320]) {
  for (const { name, path } of FOUNDATION_SCREENS) {
    test(`axe finds no violations on ${name} at ${width}`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      if (isGated(path)) await signIn(page, { sub: `e2e-axe-${width}` });
      await page.goto(path);
      await page.locator("h1").first().waitFor();
      const results = await new AxeBuilder({ page })
        .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
        .withRules(["color-contrast"])
        .analyze();
      expect(results.violations).toEqual([]);
    });
  }
}
