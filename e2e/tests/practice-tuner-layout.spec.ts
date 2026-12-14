import { test, expect, type Page } from "@playwright/test";
import { installFakeMicrophone } from "../support/microphone";
import { expectNoPageHScroll } from "../support/layout";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import { expectTargetsLargeEnough } from "../support/targets";

// Layout of the tuner well (043): 44-point targets, no horizontal overflow and the same well height
// in every state, at 320 and 1440.

test.use({ timezoneId: "America/Sao_Paulo" });

async function setUp(page: Page, width: number) {
  await page.setViewportSize({ width, height: 900 });
  await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
  await installFakeMicrophone(page, { frequency: 81.0 });
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner"] }]);
  await openPractice(page);
  await expect(page.locator("#tuner")).toBeVisible();
}

const height = async (page: Page) => Math.round((await page.locator("#tuner").boundingBox())!.height);

for (const width of [320, 1440]) {
  test(`at ${width}: targets, no overflow, equal height from start to listening`, async ({ page }) => {
    await setUp(page, width);
    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);
    const atStart = await height(page);

    await page.locator("#tuner-start").click();
    await expect(page.locator("#tuner")).toHaveAttribute("data-status", "flat");
    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);
    expect(Math.abs((await height(page)) - atStart)).toBeLessThanOrEqual(2);

    await page.locator("#tuner-string-6").click();
    expect(Math.abs((await height(page)) - atStart)).toBeLessThanOrEqual(2);
  });
}
