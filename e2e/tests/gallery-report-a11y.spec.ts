import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";

// 039 accessibility of the report flow: keyboard-only operation, focus movement, live regions,
// state in text, 44-point targets, both languages. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

const LOCALES = [
  { locale: "en-US", left: /1000 characters left/, typed: /990 characters left/ },
  { locale: "pt-BR", left: /1000 caracteres/, typed: /990 caracteres/ },
] as const;

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `report-a11y-${label}-${id}`, email: `report-a11y-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

/** Publishes a plan as an author and opens it as another signed-in user; returns the open page. */
async function openAsReader(browser: import("@playwright/test").Browser, page: Page, locale: string) {
  const authorContext = await browser.newContext({ locale });
  const author = await authorContext.newPage();
  await signIn(author, persona("a", "Ana Souza"));
  const planId = await seedPlan(author, [{ day: 1, count: 2, duration_minutes: 20 }]);
  await publishPlan(author, planId, { title: `A11y report ${Date.now()}` });
  const href = (await author.locator("#plan-published-link").getAttribute("href")) ?? "";
  await signIn(page, persona("b", "Bruno Lima"));
  await page.goto(href.slice(href.indexOf("/gallery/publications/")));
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  return authorContext;
}

for (const { locale, left, typed } of LOCALES) {
  test.describe(locale, () => {
    test.use({ locale });

    test("the whole flow works from the keyboard and focus moves where the reader is looking", async ({
      browser,
      page,
    }) => {
      const authorContext = await openAsReader(browser, page, locale);

      const open = page.locator("#gallery-report-button");
      await open.focus();
      await page.keyboard.press("Enter");

      // Focus lands on the panel heading; the control reports its state.
      await expect(page.locator("#report-panel-heading")).toBeFocused();
      await expect(open).toHaveAttribute("aria-expanded", "true");

      // Cancel returns focus to the "Report" button.
      await page.locator("#report-cancel").focus();
      await page.keyboard.press("Enter");
      await expect(page.locator("#report-panel")).toHaveCount(0);
      await expect(open).toBeFocused();
      await expect(open).toHaveAttribute("aria-expanded", "false");

      // Again, from the keyboard: pick a reason, type, send.
      await page.keyboard.press("Enter");
      await expect(page.locator("#report-panel-heading")).toBeFocused();
      await page.keyboard.press("Tab");
      await expect(page.locator("#report-reason input[type=radio]").first()).toBeFocused();
      await page.keyboard.press("ArrowDown");
      await page.keyboard.press("Space");
      await expect(page.locator("#report-reason input[type=radio]:checked")).toHaveCount(1);

      // The remaining count is a live region that follows the typing.
      const remaining = page.locator("#report-comment-remaining");
      await expect(remaining).toHaveAttribute("aria-live", "polite");
      await expect(remaining).toHaveText(left);
      await page.locator("#report-comment").focus();
      await page.keyboard.type("0123456789");
      await expect(remaining).toHaveText(typed);

      // Sending with the keyboard puts focus on the status notice.
      await page.locator("#report-send").focus();
      await page.keyboard.press("Enter");
      const received = page.locator("#report-received");
      await expect(received).toBeVisible();
      await expect(received).toBeFocused();
      await expect(received).toHaveAttribute("role", "status");

      // The state is text, not colour alone.
      await expect(page.locator("#gallery-report-sent")).toHaveText(/\S/);
      await expect(page.locator("#gallery-report-button")).toHaveCount(0);

      await authorContext.close();
    });

    test("a refused send is an alert", async ({ browser, page }) => {
      const authorContext = await openAsReader(browser, page, locale);
      await page.locator("#gallery-report-button").click();
      await page.locator("#report-send").click();
      const alert = page.locator("#report-reason-error");
      await expect(alert).toBeVisible();
      await expect(alert).toHaveAttribute("role", "alert");
      await expect(alert).toHaveText(/\S/);
      await authorContext.close();
    });

    for (const width of [320, 1440]) {
      test(`axe and 44-point targets at ${width} px in every state`, async ({ browser, page }) => {
        await page.setViewportSize({ width, height: 900 });
        const authorContext = await openAsReader(browser, page, locale);

        await expectNoViolations(page);
        await expectTargetsLargeEnough(page);

        await page.locator("#gallery-report-button").click();
        await expect(page.locator("#report-panel")).toBeVisible();
        await expectNoViolations(page);
        await expectTargetsLargeEnough(page);

        await page.locator("#report-send").click();
        await expect(page.locator("#report-reason-error")).toBeVisible();
        await expectNoViolations(page);
        await expectTargetsLargeEnough(page);

        await page.locator("label.chip:has(#report-reason-other)").click();
        await page.locator("#report-send").click();
        await expect(page.locator("#report-received")).toBeVisible();
        await expectNoViolations(page);
        await expectTargetsLargeEnough(page);

        await authorContext.close();
      });
    }
  });
}
