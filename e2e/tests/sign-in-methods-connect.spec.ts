import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { dismissWelcome, fillConsent, type Persona } from "../support/auth";
import { ageRequests, googleAccountThenSignOut, linkPathFor, newAddress, requestLink } from "../support/email-sign-in";
import {
  ageProofs,
  addLinkPathFor,
  methodRow,
  noticesFor,
  openSignInMethods,
  requestAddEmail,
  signInWithGoogle,
} from "../support/sign-in-methods";

// 067 US5: the Google-account page of 066 offers "Connect this address to that account"; after Google's
// sign-in as the holder the address is connected (SC-007: three actions after the page). A different
// Google account, an account with another email and an aged proof each sign in without connecting and
// say why.

test.use({ locale: "en-US" });

/** The simulated Google persona that holds `address`. */
function holderOf(address: string): Required<Pick<Persona, "sub" | "name" | "email">> {
  return { sub: `e2e-${address}`, name: "Ana Google", email: address };
}

/** Leaves `page` on the Google-account page of a fresh link for `address`, a Google-held address. */
async function openConnectPage(page: Page, request: APIRequestContext, address: string) {
  await requestLink(page, address);
  await page.goto(await linkPathFor(request, address));
  await expect(page.locator("#email-link-google-account")).toBeVisible();
  await expect(page.locator("#email-link-connect")).toBeVisible();
}

/** Presses "Connect" and finishes Google's sign-in as `persona`; the popup closes on its own. */
async function connectAs(page: Page, persona: Persona) {
  const [popup] = await Promise.all([page.waitForEvent("popup"), page.locator("#email-link-connect").click()]);
  await expect(popup.locator("#simulated-google-form")).toBeVisible();
  await fillConsent(popup, persona);
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(/\/plan$/);
}

test("US5-1..3: connecting lands on the destination and the address then signs in to the account", async ({
  page,
  request,
}) => {
  const address = newAddress("us5-connect");
  await googleAccountThenSignOut(page, address);
  await openConnectPage(page, request, address);

  // Three actions after the page: the button, Google's consent, its continue.
  await connectAs(page, holderOf(address));
  await expect(page.locator("#flash-info")).toBeVisible();
  await dismissWelcome(page);

  await openSignInMethods(page);
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
  await expect(page.locator("#sign-in-method-email-address")).toHaveText(address);

  // A link for the address now signs in to that same account instead of showing the Google page.
  await page.context().clearCookies();
  await ageRequests(request);
  await requestLink(page, address);
  await page.goto(await linkPathFor(request, address));
  await expect(page).toHaveURL(/\/plan$/);
  await expect(page.locator("#email-link-google-account")).toHaveCount(0);
  await expect(page.locator(".account-menu-name")).toHaveText("Ana Google");

  // Connecting the account's own address is no change anyone needs to be told about (FR-029).
  expect(await noticesFor(request, address)).toHaveLength(0);
});

test("US5-4: a different Google account signs in without connecting and shows the reason", async ({
  page,
  request,
}) => {
  const address = newAddress("us5-other");
  await googleAccountThenSignOut(page, address);
  await openConnectPage(page, request, address);

  const stranger = holderOf(newAddress("us5-stranger"));
  await connectAs(page, stranger);
  await expect(page.locator("#flash-error")).not.toBeEmpty();
  await expect(page.locator("#flash-error")).not.toContainText(address);
  await dismissWelcome(page);

  await openSignInMethods(page);
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
});

test("US5-5: an account with another email shows the 'remove it first' reason", async ({ page, request }) => {
  const address = newAddress("us5-has-email");
  const own = newAddress("us5-own-email");
  await signInWithGoogle(page, holderOf(address));
  await openSignInMethods(page);
  await requestAddEmail(page, own);
  await page.goto(await addLinkPathFor(request, own));
  await expect(page).toHaveURL(/\/account\/sign-in-methods$/);
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");

  await page.context().clearCookies();
  await openConnectPage(page, request, address);
  await connectAs(page, holderOf(address));

  await expect(page.locator("#flash-error")).toContainText(/remove it first/i);
  await dismissWelcome(page);
  await openSignInMethods(page);
  await expect(page.locator("#sign-in-method-email-address")).toHaveText(own);
});

test("US5-6: an aged proof shows the 'ask for a new link' reason and connects nothing", async ({ page, request }) => {
  const address = newAddress("us5-aged");
  await googleAccountThenSignOut(page, address);
  await openConnectPage(page, request, address);
  await ageProofs(request);

  await connectAs(page, holderOf(address));
  await expect(page.locator("#flash-error")).toContainText(/new link/i);
  await dismissWelcome(page);

  await openSignInMethods(page);
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");
});
