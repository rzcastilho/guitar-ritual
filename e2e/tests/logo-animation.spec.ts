import { test, expect, type Page } from "@playwright/test";
import { dismissWelcome, fillConsent, openConsent } from "../support/auth";
import { TUESDAY_NOON, openPractice, seedPlan } from "../support/practice";

// 026 (issue #45): the logo animation on the landing page's first visit, on an account's first
// sign-in, and as a short mark on the session summary.

const freshPersona = () => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `logo-${id}`, email: `logo-${id}@example.com`, name: "Logo Tester" };
};

/** Signs in without skipping the welcome (auth.ts's signIn skips it for every other spec). */
async function signInKeepingWelcome(page: Page, persona = freshPersona()) {
  const popup = await openConsent(page);
  await fillConsent(popup, persona);
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(/\/plan$/);
  return persona;
}

async function signOut(page: Page) {
  await page.locator("#account-menu-trigger").click();
  await page.locator("#sign-out").click();
  await expect(page).toHaveURL(/\/$|\/sign-in/);
}

test.describe("landing first visit", () => {
  // A browser that has never been here: no remembered intro.
  test.use({ storageState: { cookies: [], origins: [] } });

  test("plays once in a clean browser; a reload does not", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("#landing-hero")).toHaveClass(/is-intro/);
    await expect(page.locator("#landing-intro svg")).toBeVisible();
    await expect(page.locator("#landing-intro-skip")).toBeVisible();
    // The heading and the calls to action are in the document from the start.
    await expect(page.locator("#landing-hero-title")).toBeAttached();
    await expect(page.locator("#landing-hero-cta")).toBeAttached();

    await page.reload();
    await expect(page.locator("#landing-hero")).not.toHaveClass(/is-intro/);
    await expect(page.locator("#landing-intro-skip")).toBeHidden();
    await expect(page.locator("#landing-hero-title")).toBeVisible();
  });

  test("ends on its own and shows the hero", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("#landing-hero")).toHaveClass(/is-intro/);
    await expect(page.locator("#landing-hero")).not.toHaveClass(/is-intro/, { timeout: 15_000 });
    await expect(page.locator("#landing-hero-cta")).toBeVisible();
  });

  test("Skip jumps to the finished hero and focuses the heading", async ({ page }) => {
    await page.goto("/");
    await page.locator("#landing-intro-skip").click();
    await expect(page.locator("#landing-hero")).not.toHaveClass(/is-intro/);
    await expect(page.locator("#landing-hero-title")).toBeFocused();
    await expect(page.locator("#landing-hero-cta")).toBeVisible();
  });

  test("Skip is reachable by keyboard and Escape also skips", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("#landing-intro-skip")).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(page.locator("#landing-hero")).not.toHaveClass(/is-intro/);
    await expect(page.locator("#landing-hero-title")).toBeFocused();
  });

  test("the hero's heading and calls to action stay readable by assistive technology while it plays", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("#landing-hero")).toHaveClass(/is-intro/);
    const tree = await page.locator("#landing-hero").ariaSnapshot();
    expect(tree).toContain("heading");
    expect(tree).toContain('link "');
    expect(tree.match(/Fretmonk/g)?.length).toBe(1);
  });

  test("keyboard focus reaching the hero's content ends it", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("#landing-hero")).toHaveClass(/is-intro/);
    await page.locator("#landing-hero-cta").focus();
    await expect(page.locator("#landing-hero")).not.toHaveClass(/is-intro/);
    await expect(page.locator("#landing-hero-cta")).toBeFocused();
    await expect(page.locator("#landing-hero-cta")).toBeVisible();
  });

  test("the top bar stays usable while it plays", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("#landing-hero")).toHaveClass(/is-intro/);
    await page.locator("#landing-sign-in").click();
    await expect(page).toHaveURL(/\/sign-in/);
  });

  test("the hero does not move when the intro ends", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("#landing-hero")).toHaveClass(/is-intro/);
    const before = await page.locator("#landing-hero").boundingBox();
    const ctaBefore = await page.locator("#landing-hero-cta").boundingBox();
    await page.locator("#landing-intro-skip").click();
    await expect(page.locator("#landing-hero")).not.toHaveClass(/is-intro/);
    expect(await page.locator("#landing-hero").boundingBox()).toEqual(before);
    expect(await page.locator("#landing-hero-cta").boundingBox()).toEqual(ctaBefore);
  });

  test("under reduced motion nothing plays", async ({ page }) => {
    await page.emulateMedia({ reducedMotion: "reduce" });
    await page.goto("/");
    await expect(page.locator("#landing-hero-title")).toBeVisible();
    await expect(page.locator("#landing-hero")).not.toHaveClass(/is-intro/);
    await expect(page.locator("#landing-intro")).toBeHidden();
  });
});

test.describe("first sign-in welcome", () => {
  test("a new account sees it once; signing out and in again does not replay it", async ({ page }) => {
    const persona = await signInKeepingWelcome(page);
    await expect(page.locator("#welcome-intro")).toBeVisible();
    await expect(page.locator("#welcome-intro svg")).toBeVisible();
    // Focus starts on Skip, so a screen reader announces the welcome.
    await expect(page.locator("#welcome-intro-skip")).toBeFocused();
    // The top bar stays usable while it plays.
    await expect(page.locator("#account-menu-trigger")).toBeEnabled();

    await page.reload();
    await expect(page.locator("#plan-heading")).toBeVisible();
    await expect(page.locator("#welcome-intro")).toHaveCount(0);

    await signOut(page);
    await signInKeepingWelcome(page, persona);
    await expect(page.locator("#plan-heading")).toBeVisible();
    await expect(page.locator("#welcome-intro")).toHaveCount(0);
  });

  test("Skip ends it and focuses the page's main heading", async ({ page }) => {
    await signInKeepingWelcome(page);
    await expect(page.locator("#welcome-intro svg")).toBeVisible();
    await page.locator("#welcome-intro-skip").click();
    await expect(page.locator("#welcome-intro")).toBeHidden();
    await expect(page.locator("#plan-heading")).toBeFocused();
  });

  test("Escape ends it and focuses the page's main heading", async ({ page }) => {
    await signInKeepingWelcome(page);
    await expect(page.locator("#welcome-intro svg")).toBeVisible();
    await expect(async () => {
      await page.keyboard.press("Escape");
      await expect(page.locator("#welcome-intro")).toBeHidden({ timeout: 250 });
    }).toPass();
    await expect(page.locator("#plan-heading")).toBeFocused();
  });

  test("ends on its own and focuses the page's main heading", async ({ page }) => {
    await signInKeepingWelcome(page);
    await expect(page.locator("#welcome-intro")).toBeHidden({ timeout: 15_000 });
    await expect(page.locator("#plan-heading")).toBeFocused();
  });

  test("under reduced motion it shows the still lockup and waits for Continue", async ({ page }) => {
    await page.emulateMedia({ reducedMotion: "reduce" });
    await signInKeepingWelcome(page);
    const button = page.locator("#welcome-intro-skip");
    await expect(button).toHaveText(/Continuar|Continue/);
    await expect(page.locator('#welcome-intro [data-part="word"]')).toHaveAttribute("opacity", "1");
    await button.click();
    await expect(page.locator("#welcome-intro")).toBeHidden();
    await expect(page.locator("#plan-heading")).toBeFocused();
  });
});

test.describe("session-end mark", () => {
  test.use({ timezoneId: "America/Sao_Paulo" });

  async function finishDay(page: Page) {
    await openPractice(page);
    for (let i = 0; i < 2; i++) await page.locator("#practice-complete").click();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  }

  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInKeepingWelcome(page);
    await dismissWelcome(page);
    await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }]);
  });

  test("plays once on the summary, beside content that is usable at once", async ({ page }) => {
    await finishDay(page);
    const mark = page.locator("#practice-summary-mark");
    await expect(mark).toBeVisible();
    await expect(mark).toHaveAttribute("aria-hidden", "true");
    await expect(page.locator("#practice-summary-heading")).toBeFocused();
    await expect(page.locator("#practice-summary-plan-link")).toBeVisible();

    // Returning to the summary in the same browser session does not replay it.
    await openPractice(page, "summary");
    await expect(page.locator("#practice-summary-heading")).toBeVisible();
    await expect(page.locator("#practice-summary-mark")).toHaveCount(0);
  });

  test("the account menu turns it off", async ({ page }) => {
    await page.locator("#account-menu-trigger").click();
    await page.locator("#session-end-animation-off").click();
    await expect(page.locator("#session-end-animation-off")).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator("#session-end-animation-status")).toHaveText(/./);

    await finishDay(page);
    await expect(page.locator("#practice-summary-heading")).toBeVisible();
    await expect(page.locator("#practice-summary-mark")).toHaveCount(0);
  });

  test("under reduced motion nothing is added", async ({ page }) => {
    await page.emulateMedia({ reducedMotion: "reduce" });
    await finishDay(page);
    await expect(page.locator("#practice-summary-heading")).toBeVisible();
    await expect(page.locator("#practice-summary-mark")).toHaveCount(0);
  });
});
