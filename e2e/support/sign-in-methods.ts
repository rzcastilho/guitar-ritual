import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { dismissWelcome, fillConsent, openConsent, type Persona } from "./auth";
import { linkPathFor, newAddress, ownPlace, requestLink } from "./email-sign-in";

// 067: the linked sign-in methods screen (`/account/sign-in-methods`), reached the way a person reaches
// it. Shared by the sign-in-methods specs; the sign-in and email-link steps reuse 066's helpers.

export const SIGN_IN_METHODS_PATH = "/account/sign-in-methods";

type Email = { to: string[]; subject: string; text: string };

export type Kind = "google" | "email";

/** A simulated Google identity no other test uses. */
export function newGoogleIdentity(label: string): Required<Pick<Persona, "sub" | "name" | "email" | "picture">> {
  const email = newAddress(label);
  return { sub: `e2e-${email}`, name: "Ana Google", email, picture: "https://example.com/ana.png" };
}

/** Signs in with the simulated Google identity and leaves the browser signed in, past the welcome. */
export async function signInWithGoogle(page: Page, identity: Persona = newGoogleIdentity("google")) {
  await ownPlace(page);
  const popup = await openConsent(page);
  await fillConsent(popup, identity);
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);
  return identity;
}

/** Opens the sign-in-methods screen and waits for the LiveView to be connected. */
export async function openSignInMethods(page: Page) {
  await page.goto(SIGN_IN_METHODS_PATH);
  await expect(page.locator("#sign-in-methods-title")).toBeVisible();
  await expect(page.locator("#sign-in-methods-offline")).toBeHidden();
}

/** The row of `kind`, for assertions on `data-connected` and the address, date and buttons. */
export function methodRow(page: Page, kind: Kind) {
  return page.locator(`#sign-in-method-${kind}`);
}

/** Asks for an "add this address" link from the screen's form; the answer is the neutral message. */
export async function requestAddEmail(page: Page, address: string) {
  await page.locator("#sign-in-method-email-add").click();
  await page.locator("#add-email-address").fill(address);
  await page.locator("#add-email-submit").click();
  await expect(page.locator("#add-email-sent")).toBeVisible();
}

async function mailbox(request: APIRequestContext): Promise<Email[]> {
  const response = await request.get("/__test__/reminders/mailbox");
  const { emails } = (await response.json()) as { emails: Email[] };
  return emails;
}

/** The path and query of the newest "add this address" link sent to `address`. Same link as 066's sign-in one. */
export function addLinkPathFor(request: APIRequestContext, address: string): Promise<string> {
  return linkPathFor(request, address);
}

/** Every change notice sent to `address` (it has "sign-in method" in the subject), oldest first. */
export async function noticesFor(request: APIRequestContext, address: string): Promise<Email[]> {
  return (await mailbox(request)).filter(
    (message) => message.to.includes(address) && /sign-in method|forma de entrar|formas de entrar/i.test(message.subject),
  );
}

/** Waits until `count` change notices have reached `address`, and returns them. */
export async function waitForNotices(request: APIRequestContext, address: string, count = 1): Promise<Email[]> {
  let notices: Email[] = [];
  await expect
    .poll(
      async () => {
        notices = await noticesFor(request, address);
        return notices.length;
      },
      { timeout: 20_000 },
    )
    .toBeGreaterThanOrEqual(count);
  return notices;
}

/** Asks for a link for `address` from `/sign-in` in `page` and opens it there: signs in or creates the email account. */
export async function signInWithEmail(page: Page, request: APIRequestContext, address: string) {
  await ownPlace(page);
  await requestLink(page, address);
  await page.goto(await linkPathFor(request, address));
}

/** Moves every proof's expiry into the past (test-only route). */
export async function ageProofs(request: APIRequestContext) {
  const response = await request.post("/__test__/sign-in-methods/age-proofs");
  expect(response.status()).toBe(204);
}

/** Makes the mailbox refuse the next change notices (test-only route). */
export async function failNotices(request: APIRequestContext) {
  const response = await request.post("/__test__/sign-in-methods/fail-notices");
  expect(response.status()).toBe(204);
}
