import { test, expect, type Page } from "@playwright/test";
import { brandX, expectedBrandX } from "../support/container";
import { expectNoPageHScroll } from "../support/layout";
import { signInFresh } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";

// 020 US1: the Fretmonk wordmark and the hood symbol on every surface (contracts/brand-symbol.md).

const LOCALES = ["en-US", "pt-BR"] as const;
const PUBLIC_PAGES = ["/", "/sign-in", "/offline", "/no-such-page", "/__test__/boom"] as const;

async function expectLockup(page: Page, selector = "header .brand-lockup") {
  const lockup = page.locator(selector).first();
  await expect(lockup.locator(".brand-wordmark")).toHaveText("Fretmonk");
  const symbol = lockup.locator("svg.brand-symbol");
  await expect(symbol).toHaveAttribute("data-drawing", "reduced");
  await expect(symbol).toHaveAttribute("width", "24");
  await expect(symbol).toHaveAttribute("aria-hidden", "true");
}

for (const locale of LOCALES) {
  test.describe(`locale ${locale}`, () => {
    test.use({ locale });

    for (const path of PUBLIC_PAGES) {
      test(`${path} shows the lockup and never the old name`, async ({ page }) => {
        await page.goto(path);
        await expectLockup(page, path === "/" ? "#landing-top-bar .brand-lockup" : "header .brand-lockup");
        await expect(page).toHaveTitle(/Fretmonk/);
        await expect(page.locator("body")).not.toContainText(/guitar\s?ritual/i);
      });
    }

    test("the landing page ends with the full hood and a reduced hood in the footer", async ({ page }) => {
      await page.goto("/");
      const closing = page.locator("#landing-closing svg.brand-symbol");
      await expect(closing).toHaveAttribute("data-drawing", "full");
      await expect(closing).toHaveAttribute("width", "56");
      await expectLockup(page, "#landing-footer-lockup");
    });

    test("the signed-in top bar shows the lockup", async ({ page }) => {
      await signInFresh(page);
      await expectLockup(page);
      await expect(page).toHaveTitle(/Fretmonk/);
    });
  });
}

for (const path of ["/offline", "/__test__/boom"]) {
  test(`${path} at 1440: lockup aligned, no overflow, targets`, async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto(path);
    expect(Math.abs((await brandX(page)) - (await expectedBrandX(page)))).toBeLessThanOrEqual(2);
    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);
  });

  test(`${path} at 320: no overflow, targets`, async ({ page }) => {
    await page.setViewportSize({ width: 320, height: 800 });
    await page.goto(path);
    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);
  });
}
