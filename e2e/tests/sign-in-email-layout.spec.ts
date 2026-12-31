import { expect, type APIRequestContext, type Browser, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { brandX, expectedBrandX, mainContentBox } from "../support/container";
import {
  newAddress,
  openGoogleAccountPage,
  openNameStep,
  otherDeviceLink,
  requestLink,
} from "../support/email-sign-in";
import { expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";
import { emulateScheme, type Scheme } from "../support/theme";

// 066 FR-034, SC-008, Principle VIII: the measurable part of the layout of the email sign-in screens,
// in both themes, in both languages, at 320, 768, 1440 and 1920 points: no sideways scroll, 44-point
// targets, labelled controls, keyboard reach with a visible focus, results announced by
// `role="status"` / `role="alert"` with the focus where it was, and every card inside the page container.

const SCHEMES: Scheme[] = ["dark", "light"];
const WIDTHS = [320, 768, 1440, 1920] as const;
const LOCALES = ["en-US", "pt-BR"] as const;

type Reach = (page: Page, request: APIRequestContext, browser: Browser) => Promise<{ announced?: string }>;

/** Fields that are not labelled by a `<label>`, `aria-label` or `aria-labelledby`. */
async function unlabelledControls(page: Page): Promise<string[]> {
  return page.evaluate(() =>
    Array.from(document.querySelectorAll("input:not([type=hidden]), select, textarea"))
      .filter((control) => (control as HTMLElement).getClientRects().length > 0)
      .filter((control) => {
        const labelled = (control as HTMLInputElement).labels?.length ?? 0;
        return !labelled && !control.getAttribute("aria-label") && !control.getAttribute("aria-labelledby");
      })
      .map((control) => control.outerHTML.slice(0, 80)),
  );
}

/** Tabs through the page: every interactive element is reached and shows a focus indicator when it is. */
async function expectKeyboardReach(page: Page) {
  const interactive = await page.evaluate(
    () =>
      Array.from(document.querySelectorAll("a[href], button, input:not([type=hidden]), select, textarea"))
        .filter((el) => (el as HTMLElement).getClientRects().length > 0 && !(el as HTMLButtonElement).disabled)
        .filter((el) => !el.classList.contains("skip-link")).length,
  );
  expect(interactive, "interactive elements on the page").toBeGreaterThan(0);

  await page.evaluate(() => (document.activeElement as HTMLElement | null)?.blur());
  const reached = new Set<string>();
  const unmarked: string[] = [];
  for (let press = 0; press < interactive + 3; press++) {
    await page.keyboard.press("Tab");
    const focus = await page.evaluate(() => {
      const el = document.activeElement as HTMLElement | null;
      if (!el || el === document.body) return null;
      const style = getComputedStyle(el);
      const outline = style.outlineStyle !== "none" && parseFloat(style.outlineWidth) > 0;
      const ring = style.boxShadow !== "none";
      const own = el.id || el.outerHTML.slice(0, 60);
      return { own, marked: outline || ring, skip: el.classList.contains("skip-link") };
    });
    if (!focus || focus.skip) continue;
    reached.add(focus.own);
    if (!focus.marked) unmarked.push(focus.own);
  }
  expect(unmarked, "focused elements with no visible focus indicator").toEqual([]);
  expect(reached.size, "elements reached with Tab").toBeGreaterThanOrEqual(interactive);
}

/** Every card is inside the container; on the sign-in page the two columns start at its edge. */
async function expectInContainer(page: Page, width: number) {
  // The brand lockup sits at the container's content edge; from 1440 up the container is centred.
  const main = await mainContentBox(page);
  const brand = await brandX(page);
  const expected = width >= 1440 ? await expectedBrandX(page) : main.left;
  expect(Math.abs(brand - expected), `brand lockup at ${brand}, container edge at ${expected}`).toBeLessThanOrEqual(2);
  const outside = await page.evaluate(
    ({ left, right }) =>
      Array.from(document.querySelectorAll("#main section, #main form, #main .notice"))
        .filter((el) => (el as HTMLElement).getClientRects().length > 0)
        .map((el) => ({ id: el.id || el.className, box: el.getBoundingClientRect() }))
        .filter(({ box }) => box.left < left - 2 || box.right > right + 2)
        .map(({ id, box }) => `${id} ${Math.round(box.left)}-${Math.round(box.right)}`),
    { left: main.left, right: main.left + main.width },
  );
  expect(outside, `boxes outside the container (${main.left}-${main.left + main.width}) at ${width}`).toEqual([]);
  if ((await page.locator("#sign-in-layout").count()) > 0) {
    const column = await page.locator("#sign-in-layout").evaluate((node) => node.getBoundingClientRect().left);
    expect(Math.abs(column - main.left), "sign-in columns start at the container edge").toBeLessThanOrEqual(2);
  }
}

const STATES: Record<string, Reach> = {
  "sign-in card with the email option": async (page) => {
    await page.goto("/sign-in");
    await expect(page.locator("#email-sign-in-form")).toBeVisible();
    return {};
  },
  "refusal of an address": async (page) => {
    await page.goto("/sign-in");
    await page.locator("#email-sign-in-form").evaluate((form) => ((form as HTMLFormElement).noValidate = true));
    await page.locator("#email-sign-in-address").fill("not-an-address");
    await page.locator("#email-sign-in-submit").click();
    await expect(page.locator("#notice-email-invalid")).toBeVisible();
    return { announced: "#sign-in-alert" };
  },
  "check your email": async (page) => {
    await requestLink(page, newAddress("layout-sent"));
    return { announced: "#email-sent" };
  },
  confirmation: async (page, request, browser) => {
    await page.goto(await otherDeviceLink(browser, request));
    await expect(page.locator("#email-link-confirm")).toBeVisible();
    return {};
  },
  "expired link": async (page) => {
    await page.goto("/auth/email/open?token=garbled");
    await expect(page.locator("#email-link-expired")).toBeVisible();
    return { announced: "#email-link-expired" };
  },
  "name step": async (page, request) => {
    await openNameStep(page, request, "layout-name");
    return {};
  },
  "name step with an error": async (page, request) => {
    await openNameStep(page, request, "layout-name-error");
    await page.locator("#display-name-input").fill("a@b.co");
    await page.locator("#display-name-save").click();
    await expect(page.locator("#display-name-input")).toHaveAttribute("aria-invalid", "true");
    return { announced: "#display-name-error" };
  },
};

for (const locale of LOCALES) {
  test.describe(`email sign-in layout in ${locale}`, () => {
    test.use({ locale });

    for (const [state, reach] of Object.entries(STATES)) {
      test(`${state}: both themes at 320, 768, 1440 and 1920`, async ({ page, request, browser }) => {
        for (const scheme of SCHEMES) {
          await emulateScheme(page, scheme);
          for (const width of WIDTHS) {
            await page.setViewportSize({ width, height: 900 });
            const { announced } = await reach(page, request, browser);
            await test.step(`${scheme} ${width}`, async () => {
              await expect(page.locator("h1").first()).toBeVisible();
              await expectNoPageHScroll(page);
              await expectTargetsLargeEnough(page);
              expect(await unlabelledControls(page), "controls with no label").toEqual([]);
              await expectInContainer(page, width);

              if (announced) {
                // The result is in a live region of the right kind and the focus did not move into it.
                await expect(page.locator(announced)).toHaveAttribute("role", /^(status|alert)$/);
                const inside = await page.evaluate(
                  (selector) => document.querySelector(selector)?.contains(document.activeElement) ?? false,
                  announced,
                );
                expect(inside, "focus moved into the announced result").toBe(false);
              }
              await expectKeyboardReach(page);
            });
          }
        }
      });
    }

    test("Google-account page: both themes at 320, 768, 1440 and 1920", async ({ page, request }) => {
      for (const scheme of SCHEMES) {
        await emulateScheme(page, scheme);
        for (const width of WIDTHS) {
          await page.setViewportSize({ width, height: 900 });
          await openGoogleAccountPage(page, request, "layout-google");
          await test.step(`${scheme} ${width}`, async () => {
            await expect(page.locator("h1").first()).toBeVisible();
            await expectNoPageHScroll(page);
            await expectTargetsLargeEnough(page);
            expect(await unlabelledControls(page), "controls with no label").toEqual([]);
            await expectInContainer(page, width);
            await expectKeyboardReach(page);
          });
        }
      }
    });
  });
}
