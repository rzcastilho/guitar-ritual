import { expect, type Page } from "@playwright/test";

export type ThemePreference = "system" | "dark" | "light";
export type Scheme = "dark" | "light";

/** Emulates the device's color scheme (the `prefers-color-scheme` media feature). */
export async function emulateScheme(page: Page, scheme: Scheme) {
  await page.emulateMedia({ colorScheme: scheme });
}

/**
 * Stores `preference` for the signed-in user by pressing the theme control on the page the user
 * is on, then waits for the control to report it pressed. The page must already be signed in
 * and show `#theme-preference`.
 */
export async function setStoredPreference(page: Page, preference: ThemePreference) {
  await page.locator(`#theme-option-${preference}`).click();
  await expect(page.locator(`#theme-option-${preference}`)).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#theme-save-status")).toBeEmpty();
}

/** What the page currently paints: `data-theme` attribute (null when following the system) and the computed page background. */
export async function readApplied(page: Page) {
  return page.evaluate(() => {
    const root = document.documentElement;
    return {
      dataTheme: root.getAttribute("data-theme"),
      preference: root.getAttribute("data-theme-preference"),
      pageBackground: getComputedStyle(root).getPropertyValue("--fm-color-bg-page").trim(),
    };
  });
}

/** Number of running CSS animations and transitions; zero means a theme switch did not animate. */
export async function runningAnimations(page: Page): Promise<number> {
  return page.evaluate(() => document.getAnimations().length);
}

/**
 * Loads `url` with the app bundle held back and returns the page background computed at
 * `domcontentloaded`, i.e. what the server-rendered attributes and CSS alone paint (no JS).
 */
export async function firstPaintBackground(page: Page, url: string): Promise<string> {
  const pattern = /\/assets\/(?:js\/)?app[^/]*\.js(\?.*)?$/;
  await page.route(pattern, (route) => route.abort());
  try {
    await page.goto(url, { waitUntil: "domcontentloaded" });
    return await page.evaluate(() => getComputedStyle(document.body).backgroundColor);
  } finally {
    await page.unroute(pattern);
  }
}
