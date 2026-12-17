import { expect, type Page } from "@playwright/test";

export type Persona = {
  sub?: string;
  name?: string;
  email?: string;
  picture?: string;
  omit?: ("name" | "email" | "picture")[];
};

/** Fills the simulated Google consent screen with `persona` (defaults to its pre-filled one). */
export async function fillConsent(popup: Page, persona: Persona = {}) {
  const fields = { sub: "#sim-sub", name: "#sim-name", email: "#sim-email", picture: "#sim-picture" };
  for (const [key, selector] of Object.entries(fields)) {
    const value = persona[key as keyof typeof fields];
    if (value !== undefined) await popup.locator(selector).fill(value);
  }
  for (const field of persona.omit ?? []) await popup.locator(`#sim-omit-${field}`).check();
}

/** Presses the Google button on `/sign-in` and returns the simulator popup. */
export async function openConsent(page: Page, url = "/sign-in") {
  await page.goto(url);
  const [popup] = await Promise.all([page.waitForEvent("popup"), page.locator("#google-sign-in").click()]);
  await expect(popup.locator("#simulated-google-form")).toBeVisible();
  return popup;
}

/** Signs in through the simulated Google popup (opened from `from`) and waits to land on `destination`. */
export async function signIn(page: Page, persona: Persona = {}, destination = /\/plan$/, from = "/sign-in") {
  const popup = await openConsent(page, from);
  await fillConsent(popup, persona);
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(destination);
  await dismissWelcome(page);
}

/**
 * Skips the first-sign-in welcome (026) when this page shows it, so specs about other things
 * start on the page itself. The welcome's own spec does not call this.
 */
export async function dismissWelcome(page: Page) {
  await page.waitForLoadState("domcontentloaded");
  const welcome = page.locator("#welcome-intro");
  if ((await welcome.count()) === 0) return;
  // Escape is handled once the LiveView hook has mounted; retry until it has.
  await expect(async () => {
    await page.keyboard.press("Escape");
    await expect(welcome).toBeHidden({ timeout: 250 });
  }).toPass({ timeout: 10_000 });
  // The server stores that the welcome was seen in the background: leaving before it has would
  // show the welcome again on the next page, over the page under test.
  await expect(welcome).toHaveAttribute("data-seen", "true");
}

/** Ages this browser's session by `minutes` (test-only endpoint of the e2e build). */
export async function ageSession(page: Page, minutes: number) {
  const csrf = await page.locator("meta[name='csrf-token']").getAttribute("content");
  const response = await page.request.post("/__test__/session/age", {
    form: { minutes: String(minutes), _csrf_token: csrf ?? "" },
  });
  expect(response.status()).toBe(204);
}
