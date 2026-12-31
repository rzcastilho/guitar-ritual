import { expect, type APIRequestContext, type Browser, type Page } from "@playwright/test";
import { placeHeaders } from "./sign-in-place";
import { openConsent, fillConsent, dismissWelcome } from "./auth";

// 066: the states of the email sign-in screens, reached the way a person reaches them. Shared by the
// conformance audit and the layout spec; the sign-in-email-* specs keep their own copies of the small
// helpers, which they predate.

type Email = { to: string[]; text: string };

/** An address no other test uses. */
export function newAddress(label: string) {
  return `${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.com`;
}

/** The link of the newest message sent to `email`, waiting for the queue to deliver it. */
export async function linkPathFor(request: APIRequestContext, email: string): Promise<string> {
  let link: string | undefined;
  await expect
    .poll(
      async () => {
        const response = await request.get("/__test__/reminders/mailbox");
        const { emails } = (await response.json()) as { emails: Email[] };
        const mine = emails.filter((message) => message.to.includes(email));
        link = mine.at(-1)?.text.match(/https?:\/\/\S+\/auth\/email\/open\?token=\S+/)?.[0];
        return link;
      },
      { timeout: 20_000 },
    )
    .toBeTruthy();
  const url = new URL(link!);
  return url.pathname + url.search;
}

/** Gives the page's browser context its own client address, so the sign-in limits never count another test. */
export async function ownPlace(page: Page) {
  await page.context().setExtraHTTPHeaders(placeHeaders());
}

/** Submits the sign-in form of `/sign-in` with `email`; the answer is the "Check your email" page. */
export async function requestLink(page: Page, email: string, url = "/sign-in") {
  await page.goto(url);
  await page.locator("#email-sign-in-address").fill(email);
  await page.locator("#email-sign-in-submit").click();
  await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
  await expect(page.locator("#email-sent")).toBeVisible();
}

/** Ages the limit records so the same place and address can ask again at once (the 60-second rule). */
export async function ageRequests(request: APIRequestContext, seconds = 61) {
  const response = await request.post("/__test__/sign-in/links/age", { data: { seconds, only: "requests" } });
  expect(response.status()).toBe(204);
}

/** A link asked for in a browser of its own, so opening it in `page` is "another device": the confirmation. */
export async function otherDeviceLink(browser: Browser, request: APIRequestContext): Promise<string> {
  const email = newAddress("other-device");
  const asker = await browser.newContext({ locale: "en-US", extraHTTPHeaders: placeHeaders() });
  try {
    const page = await asker.newPage();
    await requestLink(page, email);
  } finally {
    await asker.close();
  }
  return linkPathFor(request, email);
}

/** Creates the simulated Google account of `email` and signs the browser out again. */
export async function googleAccountThenSignOut(page: Page, email: string) {
  const popup = await openConsent(page);
  await fillConsent(popup, { sub: `e2e-${email}`, name: "Ana Google", email });
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);
  await page.context().clearCookies();
}

/**
 * Leaves `page` on the Google-account page of a fresh link for a fresh Google-held address. The
 * page is rendered once (the link is used up by it) and an address may ask five times an hour, so
 * every visit has an address of its own.
 */
export async function openGoogleAccountPage(page: Page, request: APIRequestContext, label = "google") {
  const email = newAddress(label);
  await googleAccountThenSignOut(page, email);
  await requestLink(page, email);
  await page.goto(await linkPathFor(request, email));
  await expect(page.locator("#email-link-google-account")).toBeVisible();
}

/** Starts a new email account in `page` and leaves it on the display name step. */
export async function openNameStep(page: Page, request: APIRequestContext, label = "name-step") {
  await page.context().clearCookies();
  await ownPlace(page);
  const email = newAddress(label);
  await requestLink(page, email);
  await page.goto(await linkPathFor(request, email));
  await expect(page).toHaveURL(/\/account\/name/);
  await expect(page.locator("#display-name-form")).toBeVisible();
  return "/account/name";
}
