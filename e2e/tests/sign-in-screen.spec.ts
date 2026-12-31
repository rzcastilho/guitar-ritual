import { test, expect } from "@playwright/test";
import { brandX } from "../support/container";
import { LEGACY_CLASSES, SIGNED_OUT_SCREENS } from "../support/screens";

// 013 US1: the sign-in screen structure (contracts/ui-sign-in.md § 1).

test("the top bar holds only the brand and the card follows the contract order", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/sign-in");

  await expect(page.locator("#top-bar .top-bar-inner > *")).toHaveCount(1);
  await expect(page.locator("#top-bar .top-bar-inner > #brand-lockup")).toBeVisible();
  // The lockup is the only control: a link home with an accessible name (018 R-17).
  await expect(page.locator("#top-bar button")).toHaveCount(0);
  await expect(page.locator("#top-bar a")).toHaveCount(1);
  await expect(page.locator("#top-bar a#brand-lockup")).toHaveAttribute("href", "/");
  await expect(page.locator("#top-bar a#brand-lockup")).toHaveAttribute("aria-label", /.+/);

  const items = page.locator("#sign-in-features li");
  await expect(items).toHaveCount(3);
  for (const id of ["feature-plan", "feature-practice", "feature-progress"]) {
    const item = page.locator(`#${id}`);
    await expect(item.locator("[class*='hero-']")).toHaveCount(1);
    await expect(item.locator("strong")).not.toBeEmpty();
    await expect(item.locator("span span")).not.toBeEmpty();
  }

  const order = await page
    .locator("#sign-in-card > *")
    .evaluateAll((nodes) => nodes.map((node) => node.id));
  expect(order).toEqual([
    "sign-in-notice",
    "sign-in-alert",
    "sign-in-title",
    "sign-in-explain",
    "google-sign-in",
    "sign-in-data-use",
    "email-sign-in-divider",
    "email-sign-in-form",
    "sign-in-divider",
    "sign-in-agreement",
  ]);
});

test("the Google button is at least 44 tall and as wide as the card content", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/sign-in");

  const button = await page.locator("#google-sign-in").boundingBox();
  const card = await page.locator("#sign-in-card").evaluate((node) => {
    const style = getComputedStyle(node);
    const box = node.getBoundingClientRect();
    return {
      content:
        box.width -
        parseFloat(style.paddingLeft) -
        parseFloat(style.paddingRight) -
        parseFloat(style.borderLeftWidth) -
        parseFloat(style.borderRightWidth),
    };
  });

  // Google's neutral button is 52 tall (--fm-size-button-provider, 019 R-12).
  expect(button!.height).toBeGreaterThanOrEqual(52);
  expect(Math.abs(button!.width - card.content)).toBeLessThanOrEqual(1);
});

test("the light Google button looks the same in dark and light schemes", async ({ page }) => {
  const colors = async (scheme: "dark" | "light") => {
    await page.emulateMedia({ colorScheme: scheme });
    await page.goto("/sign-in");
    return page.locator("#google-sign-in").evaluate((node) => {
      const style = getComputedStyle(node);
      return [style.backgroundColor, style.color, style.borderTopColor];
    });
  };

  const dark = await colors("dark");
  const light = await colors("light");
  expect(dark).toEqual(light);
  // Google's neutral theme: #f2f2f2 fill, #1f1f1f text, no border (019 R-12).
  expect(dark).toEqual(["rgb(242, 242, 242)", "rgb(31, 31, 31)", "rgba(0, 0, 0, 0)"]);
});

test("no visible text carries an exclamation mark", async ({ page }) => {
  await page.goto("/sign-in");
  const text = await page.locator("body").innerText();
  expect(text).not.toContain("!");
});

test("US3: a blocked popup shows the blocked notice in the status region, label unchanged", async ({ page }) => {
  await page.addInitScript(() => {
    window.open = () => null;
  });
  await page.goto("/sign-in");
  const label = await page.locator("#google-sign-in-label").textContent();
  await page.locator("#google-sign-in").click();

  await expect(page.locator("#sign-in-notice #notice-blocked")).toBeVisible();
  await expect(page.locator("#sign-in-card .notice:visible")).toHaveCount(1);
  await expect(page.locator("#google-sign-in-label")).toHaveText(label ?? "");
});

test("US3: a failed outcome sits in the alert region with the triangle and no exclamation mark", async ({ page }) => {
  await page.goto("/sign-in?outcome=failed");
  await expect(page.locator("[role=alert] #notice-failed .notice-icon")).toBeVisible();
  await expect(page.locator("#google-sign-in-label")).toHaveText("Tentar de novo com Google");
  expect(await page.locator("body").innerText()).not.toContain("!");
});

// 013 US4: the phone and desktop layouts (contracts/ui-sign-in.md § 1.1).

test("US4: at 360 the card stacks below the intro, headline 26px, button fills the card", async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 800 });
  await page.goto("/sign-in");

  const intro = await page.locator("#sign-in-intro").boundingBox();
  const card = await page.locator("#sign-in-card").boundingBox();
  expect(card!.y).toBeGreaterThanOrEqual(intro!.y + intro!.height - 1);

  const size = await page.locator("#sign-in-headline").evaluate((n) => getComputedStyle(n).fontSize);
  expect(size).toBe("26px");

  const button = await page.locator("#google-sign-in").boundingBox();
  const content = await page.locator("#sign-in-card").evaluate((node) => {
    const s = getComputedStyle(node);
    return (
      node.getBoundingClientRect().width -
      parseFloat(s.paddingLeft) - parseFloat(s.paddingRight) -
      parseFloat(s.borderLeftWidth) - parseFloat(s.borderRightWidth)
    );
  });
  expect(button!.height).toBeGreaterThanOrEqual(44);
  expect(Math.abs(button!.width - content)).toBeLessThanOrEqual(1);
});

test("US4: at 1440 the headline is 44px and intro and card share a row, left-aligned in 1120", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/sign-in");

  const size = await page.locator("#sign-in-headline").evaluate((n) => getComputedStyle(n).fontSize);
  expect(size).toBe("44px");

  const intro = await page.locator("#sign-in-intro").boundingBox();
  const card = await page.locator("#sign-in-card").boundingBox();
  // The two columns are top-aligned (019 R-10), so their tops match.
  expect(Math.abs(intro!.y - card!.y)).toBeLessThanOrEqual(1);
  expect(card!.x).toBeGreaterThan(intro!.x + intro!.width - 1);

  const layout = await page.locator("#sign-in-layout").boundingBox();
  expect(layout!.width).toBeLessThanOrEqual(1120);
  // The content column starts at the brand's left edge, the same x as on every other screen.
  expect(Math.abs(layout!.x - (await brandX(page)))).toBeLessThanOrEqual(2);
  // ... and 48 px (space.13) below the header.
  const header = await page.locator("#top-bar").boundingBox();
  expect(Math.abs(layout!.y - (header!.y + header!.height) - 48)).toBeLessThanOrEqual(2);
});

for (const path of ["/sign-in", "/terms", "/privacy", "/offline", "/this-path-does-not-exist", "/__test__/boom"]) {
  for (const width of [320, 360, 1440, 1920]) {
    test(`US4: ${path} at ${width}px has no horizontal scroll`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await page.goto(path);
      const fits = await page.evaluate(
        () => document.documentElement.scrollWidth <= document.documentElement.clientWidth,
      );
      expect(fits).toBe(true);
    });
  }
}

test("no public page keeps a class of the old stylesheet", async ({ page }) => {
  for (const { name, path } of SIGNED_OUT_SCREENS) {
    await page.goto(path);
    for (const cls of LEGACY_CLASSES) {
      await expect(page.locator(`.${cls}`), `${name} .${cls}`).toHaveCount(0);
    }
  }
});
