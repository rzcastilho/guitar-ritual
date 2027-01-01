import { expect, type Page } from "@playwright/test";

/**
 * Puts the signed-in account's trial at a state and an instant (spec 072 test route). `none` deletes
 * it. The CSRF token is on any page of the signed-in session.
 */
export async function setTrial(
  page: Page,
  state: "none" | "running" | "paused" | "ended" | "converted",
  startsAt?: Date,
  options: { announced?: boolean } = {},
) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const form: Record<string, string> = { state, _csrf_token: csrf };
  if (startsAt) form.starts_at = startsAt.toISOString();
  if (options.announced) form.announced = "true";
  const response = await page.request.post("/__test__/billing/trial", { form });
  expect([200, 204]).toContain(response.status());
}

/**
 * Takes the trial off the signed-in account. The 070/071 billing specs open the shop after the
 * account signs in and expect a plain Free account (R-17): a trial would make it Pro.
 */
export async function clearTrial(page: Page) {
  await setTrial(page, "none");
}

/**
 * Opens the shop (spec 070 test route) before anyone signs in, so the accounts made afterwards start
 * a trial (spec 072). The CSRF token is on the sign-in page.
 */
export async function openShop(page: Page) {
  await page.goto("/sign-in");
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/sales", { form: { open: "true", _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

/**
 * Closes the shop (spec 070 test route) for a spec about the closed wording of the public pages. The
 * billing specs keep the shop open, and the switch is global to the server.
 */
export async function closeShop(page: Page) {
  await page.goto("/sign-in");
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/sales", { form: { open: "false", _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

export type LaunchStatements = { by?: string; terms_published?: boolean; test_purchase_passed?: boolean };

async function csrf(page: Page) {
  return (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
}

/**
 * Runs the team's opening action (spec 072 test route; no product route reaches it) and returns its
 * answer: `{result: "opened" | "already_open" | "refused", info | missing}`.
 */
export async function launchOpen(page: Page, statements: LaunchStatements = {}) {
  const form: Record<string, string> = { _csrf_token: await csrf(page) };
  for (const [key, value] of Object.entries(statements)) form[key] = String(value);
  const response = await page.request.post("/__test__/billing/launch/open", { form });
  expect(response.status()).toBe(200);
  return response.json();
}

/** Runs the closing action (spec 072 test route): running trials pause and everyone is Pro. */
export async function launchClose(page: Page, by = "e2e") {
  const response = await page.request.post("/__test__/billing/launch/close", { form: { by, _csrf_token: await csrf(page) } });
  expect(response.status()).toBe(200);
  return response.json();
}

/** Turns the in-product cancelling capability on or off, so a spec sees the opening refuse without it. */
export async function setCancelInProduct(page: Page, available: boolean) {
  const response = await page.request.post("/__test__/billing/cancel-in-product", {
    form: { available: String(available), _csrf_token: await csrf(page) },
  });
  expect(response.status()).toBe(204);
}

/**
 * Runs the trial sweep once (spec 072 test route), at `now` when given: the notice 72 hours before
 * the end and the end itself. Returns the count of each pass.
 */
export async function runTrialSweep(page: Page, now?: Date) {
  const form: Record<string, string> = { _csrf_token: await csrf(page) };
  if (now) form.now = now.toISOString();
  const response = await page.request.post("/__test__/billing/trial-sweep", { form });
  expect(response.status()).toBe(200);
  return response.json() as Promise<{ granted: number; noticed: number; ended: number }>;
}
