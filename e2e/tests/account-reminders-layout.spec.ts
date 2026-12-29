import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signIn } from "../support/auth";
import { expectLayoutSound, expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// 063 practice reminders: the Reminders screen and the turn-off pages at 320 and 1440 wide, in both
// languages, with 44-point targets, visible focus, one level 1 heading and the offline notice
// (FR-007, FR-008, FR-031, SC-008).

const WIDTHS = [320, 1440] as const;
const LANGUAGES = [
  { locale: "en-US", title: "Reminders", offTitle: "Reminders are off" },
  { locale: "pt-BR", title: "Lembretes", offTitle: "Os lembretes estão desligados" },
] as const;

function persona(locale: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `reminders-layout-${locale}-${id}`, email: `reminders-layout-${id}@example.com`, name: "Layout Tester" };
}

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

async function expectSoundPage(page: Page) {
  await expect(page.locator("h1")).toHaveCount(1);
  await expectNoPageHScroll(page);
  await expectLayoutSound(page);
  await expectTargetsLargeEnough(page);
  await expectNoViolations(page);
}

/** Tabbing reaches the control and draws a ring: an outline or a shadow that is not none. */
async function expectFocusRing(page: Page, selector: string) {
  const target = page.locator(selector);
  await page.evaluate(() => (document.activeElement as HTMLElement | null)?.blur());
  let reached = false;
  for (let step = 0; step < 40 && !reached; step++) {
    await page.keyboard.press("Tab");
    reached = await target.evaluate((element) => element === document.activeElement);
  }
  expect(reached, `Tab reaches ${selector}`).toBe(true);
  const ring = await target.evaluate((element) => {
    const style = getComputedStyle(element);
    return {
      outline: style.outlineStyle !== "none" && parseFloat(style.outlineWidth) > 0,
      shadow: style.boxShadow !== "none",
    };
  });
  expect(ring.outline || ring.shadow, `${selector} has a visible focus ring`).toBe(true);
}

for (const { locale, title, offTitle } of LANGUAGES) {
  test.describe(`${locale}`, () => {
    test.use({ locale, timezoneId: "America/Sao_Paulo" });

    for (const width of WIDTHS) {
      test(`the Reminders screen at ${width} px: off, on, with the zone offer`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await signIn(page, persona(locale));
        await page.goto("/account/reminders");
        await expect(page.locator(".phx-connected").first()).toBeVisible();
        await expect(page.locator("#reminders-title")).toHaveText(title);

        // Off, never saved: no time, no zone.
        await expect(page.locator("#reminders")).toHaveAttribute("data-state", "off-never");
        await expectSoundPage(page);

        // On: the time select appears with 19:00; every control takes focus with a ring.
        await page.locator("#reminders-enabled-on").click();
        await expect(page.locator("#reminders-time")).toHaveValue("19:00");
        await expectSoundPage(page);
        for (const selector of ["#reminders-enabled-off", "#reminders-enabled-on", "#reminders-time", "#reminders-save"]) {
          await expectFocusRing(page, selector);
        }

        await page.locator("#reminders-save").click();
        await expect(page.locator("#reminders-status")).toHaveText(/\S/);
        await expect(page.locator("#reminders")).toHaveAttribute("data-state", "on");
        await expectSoundPage(page);
      });

      test(`the turn-off pages at ${width} px: match and no match`, async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await signIn(page, persona(locale));
        const response = await page.request.get("/__test__/reminders/off-link");
        expect(response.status()).toBe(200);
        const { path } = (await response.json()) as { path: string };

        const visitor = await page.context().browser()!.newContext({ locale, viewport: { width, height: 900 } });
        const bare = await visitor.newPage();
        await bare.goto(path);
        await expect(bare.locator("#reminders-off-title")).toHaveText(offTitle);
        await expect(bare.locator("#reminders-off-open")).toBeVisible();
        await expectSoundPage(bare);

        await bare.goto("/reminders/off/garbled");
        await expect(bare.locator("#reminders-off-invalid-title")).toBeVisible();
        await expect(bare.locator("#reminders-off-sign-in")).toBeVisible();
        await expectSoundPage(bare);
        await visitor.close();
      });
    }

    test("offline: the notice shows, Save is disabled and going back online restores it", async ({ page, context }) => {
      await signIn(page, persona(locale));
      await page.goto("/account/reminders");
      await expect(page.locator(".phx-connected").first()).toBeVisible();
      await page.locator("#reminders-enabled-on").click();
      await expect(page.locator("#reminders-offline")).toBeHidden();

      // The socket of a page already open stays up under `setOffline`, so it is closed as a lost
      // connection would close it.
      await context.setOffline(true);
      await page.evaluate(() => (window as unknown as { liveSocket: { disconnect(): void } }).liveSocket.disconnect());
      await expect(page.locator("#reminders-offline")).toBeVisible();
      await expect(page.locator("#reminders-save")).toHaveAttribute("aria-disabled", "true");
      await expectNoViolations(page);

      await context.setOffline(false);
      await page.evaluate(() => (window as unknown as { liveSocket: { connect(): void } }).liveSocket.connect());
      await expect(page.locator("#reminders-offline")).toBeHidden();
      await expect(page.locator("#reminders-save")).not.toHaveAttribute("aria-disabled", "true");
    });
  });
}
