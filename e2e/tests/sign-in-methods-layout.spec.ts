import { expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { test } from "../support/sign-in-place";
import { googleAccountThenSignOut, linkPathFor, newAddress, requestLink } from "../support/email-sign-in";
import { expectLayoutSound, expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";
import {
  addLinkPathFor,
  newGoogleIdentity,
  openSignInMethods,
  requestAddEmail,
  signInWithGoogle,
} from "../support/sign-in-methods";

// 067 US7 / FR-041 / SC-009 (Principle VIII): the sign-in methods screen and the two changed states of
// `/auth/email/open` hold from 320 to 1920 points, in both languages and both themes: no horizontal
// scroll, 44-point targets, every control named, visible focus, no information by colour alone,
// reduced motion respected.

const WIDTHS = [320, 768, 1440, 1920] as const;
const LANGUAGES = [
  { locale: "en-US", title: "Sign-in methods" },
  { locale: "pt-BR", title: "Formas de entrar" },
] as const;
const THEMES = ["light", "dark"] as const;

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

/** Every button and link on the page has an accessible name. */
async function expectNamedControls(page: Page) {
  const unnamed = await page.evaluate(() =>
    Array.from(document.querySelectorAll("a[href], button, input:not([type=hidden])"))
      .filter((e) => e.getClientRects().length > 0)
      .filter((e) => {
        const label = (e as HTMLElement).innerText?.trim() || e.getAttribute("aria-label") || (e as HTMLInputElement).labels?.[0]?.textContent?.trim();
        return !label;
      })
      .map((e) => e.outerHTML.slice(0, 80)),
  );
  expect(unnamed).toEqual([]);
}

/** Tabbing reaches the control and draws a ring: an outline or a shadow that is not none. */
async function expectFocusRing(page: Page, selector: string) {
  const target = page.locator(selector);
  await page.evaluate(() => (document.activeElement as HTMLElement | null)?.blur());
  let reached = false;
  for (let step = 0; step < 60 && !reached; step++) {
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

for (const { locale, title } of LANGUAGES) {
  for (const colorScheme of THEMES) {
    test.describe(`${locale}, ${colorScheme}`, () => {
      test.use({ locale, colorScheme, reducedMotion: "reduce" });

      for (const width of WIDTHS) {
        test(`the screen at ${width} px with one method, with the form open, and with both`, async ({ page, request }) => {
          await page.setViewportSize({ width, height: 900 });
          await signInWithGoogle(page, newGoogleIdentity(`us7-layout-${locale}`));
          await openSignInMethods(page);
          await expect(page.locator("#sign-in-methods-title")).toHaveText(title);

          // One method: Remove is inert but focusable, and the hint says why (not by colour alone).
          await expectSoundPage(page);
          await expectNamedControls(page);
          await expect(page.locator("#sign-in-method-google-remove")).toHaveAttribute("aria-describedby", "sign-in-methods-last-hint");
          for (const selector of ["#sign-in-method-google-remove", "#sign-in-method-email-add"]) {
            await expectFocusRing(page, selector);
          }

          // The add form open: the field has a label, the submit is the one accent fill.
          await page.locator("#sign-in-method-email-add").click();
          await expect(page.locator("#add-email-form")).toBeVisible();
          await expectSoundPage(page);
          await expectNamedControls(page);
          await expectFocusRing(page, "#add-email-address");
          await expectFocusRing(page, "#add-email-submit");

          // Both methods, and the removal dialog: operated by keyboard, focus visible, Escape closes.
          const address = newAddress(`us7-layout-${width}`);
          await requestAddEmail(page, address);
          await page.goto(await addLinkPathFor(request, address));
          await expect(page.locator("#sign-in-method-email")).toHaveAttribute("data-connected", "true");
          await expectSoundPage(page);

          await page.locator("#sign-in-method-email-remove").focus();
          await page.keyboard.press("Enter");
          const dialog = page.locator("#remove-method-dialog");
          await expect(dialog).toBeVisible();
          await expectNoPageHScroll(page);
          await expect(page.locator("#remove-method-cancel")).toBeFocused();
          await expectFocusRing(page, "#remove-method-confirm");
          await page.keyboard.press("Escape");
          await expect(dialog).toBeHidden();
          await expect(page.locator("#sign-in-method-email-remove")).toBeFocused();
        });
      }

      test("the two states of the email link page at 320 and 1920 px", async ({ page, request }) => {
        for (const width of [320, 1920]) {
          await page.setViewportSize({ width, height: 900 });

          // "Open this link where you asked for it": an add-address link opened with no session of the
          // account that asked for it.
          await page.context().clearCookies();
          await signInWithGoogle(page, newGoogleIdentity(`us7-layout-wrong-${width}`));
          const added = newAddress(`us7-layout-wrong-added-${width}`);
          await openSignInMethods(page);
          await requestAddEmail(page, added);
          const addLink = await addLinkPathFor(request, added);
          await page.context().clearCookies();
          await page.goto(addLink);
          await expect(page.locator("#email-link-wrong-account")).toBeVisible();
          await expect(page.locator("h1")).toHaveCount(1);
          await expectSoundPage(page);
          await expectNamedControls(page);

          // The Google-account page with its "Connect" button.
          const address = newAddress(`us7-layout-connect-${width}`);
          await googleAccountThenSignOut(page, address);
          await requestLink(page, address);
          await page.goto(await linkPathFor(request, address));
          await expect(page.locator("#email-link-connect")).toBeVisible();
          await expectSoundPage(page);
          await expectNamedControls(page);
          await expectFocusRing(page, "#email-link-connect");
        }
      });
    });
  }
}
