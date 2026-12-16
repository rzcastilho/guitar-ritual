import { test, expect } from "@playwright/test";
import { expectLayoutSound } from "../support/layout";

// 017 US4: the page holds together from 320 to 1920 px and at 200 % text zoom
// (contracts/ui-landing.md § 7).

const WIDTHS = [320, 360, 768, 1280, 1920] as const;

for (const width of WIDTHS) {
  test(`layout is sound at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 800 });
    await page.goto("/");
    await expect(page.locator("#landing-hero-cta")).toBeVisible();
    await expectLayoutSound(page);
  });
}

test("layout is sound at 200 % text zoom", async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto("/");
  await page.addStyleTag({ content: "html { font-size: 200% !important; }" });
  await expectLayoutSound(page);

  await page.setViewportSize({ width: 360, height: 800 });
  await expectLayoutSound(page);
});

test("at 360 px the nav is hidden while the lockup, sign-in and hero CTA stay reachable", async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 800 });
  await page.goto("/");

  await expect(page.locator("#landing-nav")).toBeHidden();
  await expect(page.locator("#landing-sign-in")).toBeVisible();
  await expect(page.locator("header a[href='/']").first()).toBeVisible();
  await page.locator("#landing-hero-cta").scrollIntoViewIfNeeded();
  await expect(page.locator("#landing-hero-cta")).toBeInViewport();
});

// 045 L22: the landing radii are 20 and 28 and cards in one row are equally tall.
test("cards and the demo frame have radius 20, the closing panel 28, and the lower cards match heights", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/");
  await expect(page.locator("#landing-hero-cta")).toBeVisible();
  const radius = (selector: string) =>
    page.locator(selector).first().evaluate((e) => getComputedStyle(e).borderTopLeftRadius);
  expect(await radius(".landing-card")).toBe("20px");
  expect(await radius(".landing-demo-frame")).toBe("20px");
  expect(await radius(".landing-closing-panel")).toBe("28px");
  const heights = await page.locator("#landing-card-tools, #landing-card-video").evaluateAll((all) =>
    all.map((e) => e.getBoundingClientRect().height),
  );
  expect(heights).toHaveLength(2);
  expect(Math.abs(heights[0] - heights[1])).toBeLessThanOrEqual(1);
});
