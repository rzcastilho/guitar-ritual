import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";

// US2: navigate the frame of the internal screens.
const items = ["plan", "practice", "exercises"];

test("menu highlight moves with a non-color cue", async ({ page }) => {
  await signIn(page);
  await page.goto("/plan");
  for (const id of items) {
    await page.locator(`nav a[href='/${id}']`).click();
    await expect(page).toHaveURL(new RegExp(`/${id}$`));
    await expect(page.locator("main h1")).toBeVisible();
    await expect(page.locator("nav [aria-current='page']")).toHaveCount(1);
    const current = page.locator(`nav a[href='/${id}']`);
    await expect(current).toHaveAttribute("aria-current", "page");
    const other = page.locator(`nav a:not([aria-current])`).first();
    const style = (l: typeof current) =>
      l.evaluate((e) => {
        const s = getComputedStyle(e);
        return { weight: s.fontWeight, bar: s.borderBottomWidth };
      });
    const a = await style(current);
    const b = await style(other);
    expect(a.weight).not.toBe(b.weight);
    expect(a.bar).toBe("3px");
  }
});

for (const width of [320, 768, 1920]) {
  test(`menu visible and not collapsed at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signIn(page);
    await page.goto("/plan");
    for (const id of items) await expect(page.locator(`nav a[href='/${id}']`)).toBeVisible();
  });
}
