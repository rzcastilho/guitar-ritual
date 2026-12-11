import { expect, type BrowserContext, type Page } from "@playwright/test";

export type LoadScreen = "exercises" | "plan" | "practice" | "progress";
export type IndicatorState = "saving" | "saved" | "not_saved";

async function csrf(page: Page) {
  return (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
}

/** Makes the next load of `screen` fail once on the server. */
export async function failNextLoad(page: Page, screen: LoadScreen) {
  const response = await page.request.post("/__test__/loads/fail-next", {
    form: { _csrf_token: await csrf(page), screen },
  });
  expect(response.status()).toBe(204);
}

/** Makes the next load of `screen` answer `ms` milliseconds late, once (0–15000). */
export async function delayNextLoad(page: Page, screen: LoadScreen, ms: number) {
  const response = await page.request.post("/__test__/loads/delay-next", {
    form: { _csrf_token: await csrf(page), screen, ms: String(ms) },
  });
  expect(response.status()).toBe(204);
}

/** Waits until the save indicator `selector` (e.g. `#plan-save-indicator`) reports `state`. */
export async function expectIndicator(page: Page, selector: string, state: IndicatorState) {
  await expect(page.locator(`${selector} [data-state='${state.replace("_", "-")}'], ${selector}[data-state='${state.replace("_", "-")}']`)).toBeVisible();
}

/** Goes offline or back online for the whole browser context. */
export async function setOffline(context: BrowserContext, offline: boolean) {
  await context.setOffline(offline);
}
