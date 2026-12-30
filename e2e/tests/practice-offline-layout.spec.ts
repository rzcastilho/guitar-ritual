import { test, expect, type Page } from "@playwright/test";
import { keepPlanOnDevice, todayWeekday } from "../support/practice";
import { expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";
import { emulateScheme, type Scheme } from "../support/theme";

// 065 layout checks (Principle VIII, FR-027, SC-008): every new or changed screen state at 320 and
// 1440 px wide, in both themes and both languages: no page-level horizontal scroll, every interactive
// element at least 44 x 44, each new element's edges aligned to its page container, and keyboard
// reachability with a visible focus ring.

test.use({ timezoneId: "America/Sao_Paulo" });

const WIDTHS = [320, 1440] as const;
const SCHEMES: Scheme[] = ["dark", "light"];
const LANGUAGES = [
  { locale: "en-US", back: "Back to today's practice", stay: "Stay signed in" },
  { locale: "pt-BR", back: "Voltar à prática de hoje", stay: "Continuar conectado" },
] as const;

const PLAN = () => [
  {
    day: todayWeekday(),
    count: 1,
    duration_minutes: 5,
    clips: [{ video_id: "dQw4w9WgXcQ", start: 0, end: 30, name: "Intro" }],
  },
];

/** Tabbing reaches the control and draws a ring: an outline or a shadow that is not none. */
async function expectFocusRing(page: Page, selector: string) {
  const target = page.locator(selector);
  await page.evaluate(() => (document.activeElement as HTMLElement | null)?.blur());
  let reached = false;
  for (let step = 0; step < 80 && !reached; step++) {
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

/** Left and right edges of `selector`, rounded to the pixel. */
async function edges(page: Page, selector: string) {
  const box = (await page.locator(selector).first().boundingBox())!;
  return { left: Math.round(box.x), right: Math.round(box.x + box.width) };
}

/** The element's edges lie inside the container's, and its left edge is the container's. */
async function expectAligned(page: Page, selector: string, container: string) {
  const inner = await edges(page, selector);
  const outer = await edges(page, container);
  expect(inner.left, `${selector} left edge on ${container}`).toBe(outer.left);
  expect(inner.right, `${selector} right edge inside ${container}`).toBeLessThanOrEqual(outer.right);
}

/** The element's edges lie inside the container's (it sits in a padded card of the container). */
async function expectInside(page: Page, selector: string, container: string) {
  const inner = await edges(page, selector);
  const outer = await edges(page, container);
  expect(inner.left, `${selector} left edge inside ${container}`).toBeGreaterThanOrEqual(outer.left);
  expect(inner.right, `${selector} right edge inside ${container}`).toBeLessThanOrEqual(outer.right);
}

async function expectSoundState(page: Page) {
  await expectNoPageHScroll(page);
  await expectTargetsLargeEnough(page);
}

for (const { locale, back, stay } of LANGUAGES) {
  test.describe(`${locale}`, () => {
    test.use({ locale });

    for (const scheme of SCHEMES) {
      for (const width of WIDTHS) {
        test(`kept-plan /practice offline at ${width} px, ${scheme}`, async ({ page, context }) => {
          await page.setViewportSize({ width, height: 900 });
          await emulateScheme(page, scheme);
          await keepPlanOnDevice(page, PLAN());
          await context.setOffline(true);
          await page.goto("/practice");
          await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");

          await expect(page.locator("#practice-plan-from")).toBeVisible();
          await expect(page.locator("[id^='practice-media-offline-']")).toBeVisible();
          await expectSoundState(page);
          // The line and the notice sit in the column of the session, not off to a side.
          await expectAligned(page, "#practice-plan-from", "#practice-offline-root");
          await expectInside(page, "[id^='practice-media-offline-']", "#practice-offline-root");
          await expectFocusRing(page, "#practice-start");
        });

        test(`/offline notice with the way back at ${width} px, ${scheme}`, async ({ page, context }) => {
          await page.setViewportSize({ width, height: 900 });
          await emulateScheme(page, scheme);
          await keepPlanOnDevice(page, PLAN());
          await context.setOffline(true);
          await page.goto("/plan");

          await expect(page.locator("#offline-notice")).toBeVisible();
          const link = page.locator("#offline-notice-back-to-practice");
          await expect(link).toBeVisible();
          await expect(link).toHaveText(back);
          await expectSoundState(page);
          await expectAligned(page, "#offline-notice-back-to-practice", "#offline-notice");
          await expectFocusRing(page, "#offline-notice-back-to-practice");
          await expectFocusRing(page, "#try-again");
        });

        test(`account menu sign-out warning at ${width} px, ${scheme}`, async ({ page, context }) => {
          await page.setViewportSize({ width, height: 900 });
          await emulateScheme(page, scheme);
          await keepPlanOnDevice(page, PLAN());

          // The server hears nothing while the route is on, so the entry stays pending.
          await context.route("**/practice/facts", (route) => route.abort("failed"));
          page.on("dialog", (dialog) => void dialog.accept());
          await page.locator("#practice-complete").click();
          await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");

          await page.goto("/plan");
          await page.locator("#account-menu-trigger").click();
          await expect(page.locator("#account-menu-panel")).toBeVisible();
          await page.locator("#sign-out").click();

          await expect(page.locator("#sign-out-warning")).toBeVisible();
          await expect(page.locator("#sign-out-cancel")).toHaveText(stay);
          await expectSoundState(page);
          await expectAligned(page, "#sign-out-warning", "#sign-out-form");
          await expectAligned(page, "#sign-out-confirm", "#sign-out-warning");
          await expectAligned(page, "#sign-out-cancel", "#sign-out-warning");
          await expectFocusRing(page, "#sign-out-confirm");
          await expectFocusRing(page, "#sign-out-cancel");
        });
      }
    }
  });
}
