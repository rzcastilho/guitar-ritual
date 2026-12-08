import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import AxeBuilder from "@axe-core/playwright";
import { SCREENS, isGated, isServed } from "../support/screens";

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
