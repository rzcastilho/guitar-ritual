import { test, expect } from "@playwright/test";
import { dismissWelcome, signIn } from "../support/auth";
import { openShop, setTrial } from "../support/billing";
import { expectNoPageHScroll } from "../support/layout";

// 072 US1: the trial line of the account menu fits at 320 and 1440 points, with and without the end
// date, in both languages, and stays a 44-point target.

const DAY = 86_400_000;
const WIDTHS = [320, 1440] as const;
const LANGUAGES = ["en-US", "pt-BR"] as const;

for (const locale of LANGUAGES) {
  for (const width of WIDTHS) {
    test(`the trial line fits at ${width} points in ${locale}`, async ({ browser }) => {
      const context = await browser.newContext({ locale, viewport: { width, height: 900 } });
      const page = await context.newPage();
      try {
        await openShop(page);
        const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
        await signIn(page, { sub: `trial-layout-${id}`, email: `trial-layout-${id}@example.com`, name: "Layout Tester" });
        await dismissWelcome(page);

        for (const startedDaysAgo of [0, 12]) {
          await setTrial(page, "running", new Date(Date.now() - startedDaysAgo * DAY));
          await page.reload();
          await page.locator("#account-menu-trigger").click();

          const line = page.locator("#account-menu-trial");
          await expect(line).toBeVisible();
          const box = await line.boundingBox();
          const panel = await page.locator("#account-menu-panel").boundingBox();
          expect(box!.height).toBeGreaterThanOrEqual(44);
          expect(box!.x).toBeGreaterThanOrEqual(panel!.x - 1);
          expect(box!.x + box!.width).toBeLessThanOrEqual(panel!.x + panel!.width + 1);
          await expectNoPageHScroll(page);
        }
      } finally {
        await context.close();
      }
    });
  }
}

// 072 US6 and US2: the open-shop landing section and the announcement notice fit at 320 and 1440 points in
// both languages, with no page-wide horizontal scroll.
for (const locale of LANGUAGES) {
  for (const width of WIDTHS) {
    test(`the landing tiers fit at ${width} points in ${locale}`, async ({ browser }) => {
      const context = await browser.newContext({ locale, viewport: { width, height: 900 } });
      const page = await context.newPage();
      try {
        await openShop(page);
        await page.goto(locale === "pt-BR" ? "/pt-BR" : "/");

        const tiers = page.locator("#landing-tiers");
        await tiers.scrollIntoViewIfNeeded();
        await expect(tiers).toBeVisible();
        for (const id of ["#landing-tier-free", "#landing-tier-pro", "#landing-prices"]) {
          const box = await page.locator(id).boundingBox();
          expect(box!.x).toBeGreaterThanOrEqual(-1);
          expect(box!.x + box!.width).toBeLessThanOrEqual(width + 1);
        }
        for (const id of ["#landing-terms-link", "#landing-privacy-link"]) {
          expect((await page.locator(id).boundingBox())!.height).toBeGreaterThanOrEqual(44);
        }
        await expectNoPageHScroll(page);
      } finally {
        await context.close();
      }
    });

    test(`the announcement fits at ${width} points in ${locale}`, async ({ browser }) => {
      const context = await browser.newContext({ locale, viewport: { width, height: 900 } });
      const page = await context.newPage();
      try {
        await openShop(page);
        const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
        await signIn(page, { sub: `notice-layout-${id}`, email: `notice-layout-${id}@example.com`, name: "Layout Tester" });
        await dismissWelcome(page);
        await setTrial(page, "running", new Date(), { announced: true });
        await page.goto("/plan");

        const notice = page.locator("#trial-announcement");
        await expect(notice).toBeVisible();
        const box = await notice.boundingBox();
        expect(box!.x).toBeGreaterThanOrEqual(-1);
        expect(box!.x + box!.width).toBeLessThanOrEqual(width + 1);
        expect((await page.locator("#trial-announcement-dismiss-button").boundingBox())!.height).toBeGreaterThanOrEqual(44);
        await expectNoPageHScroll(page);
      } finally {
        await context.close();
      }
    });
  }
}
