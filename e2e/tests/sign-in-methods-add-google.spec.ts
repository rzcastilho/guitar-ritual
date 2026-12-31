import { expect, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { ageSession, dismissWelcome, fillConsent, openConsent } from "../support/auth";
import { createExercise } from "../support/exercises";
import { linkPathFor, newAddress, ownPlace, requestLink } from "../support/email-sign-in";
import {
  SIGN_IN_METHODS_PATH,
  methodRow,
  newGoogleIdentity,
  openSignInMethods,
  signInWithGoogle,
} from "../support/sign-in-methods";

// 067 US2: an email account adds Google through the existing popup sign-in and then signs in with
// Google to the same account (SC-001); leaving Google's sign-in unfinished adds nothing; a browser
// that is signed out when Google returns runs the usual sign-in (FR-009).

/** Creates an email account named `name` in `page` and leaves it on the Plan, past the welcome. */
async function signUpByEmail(page: Page, request: Parameters<typeof linkPathFor>[0], address: string, name: string) {
  await ownPlace(page);
  await requestLink(page, address);
  await page.goto(await linkPathFor(request, address));
  await expect(page).toHaveURL(/\/account\/name/);
  await page.locator("#display-name-input").fill(name);
  await page.locator("#display-name-save").click();
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);
}

/** Presses "Add with Google" on the screen and returns the simulator popup. */
async function openAddGoogle(page: Page) {
  const [popup] = await Promise.all([page.waitForEvent("popup"), page.locator("#sign-in-method-google-add").click()]);
  await expect(popup.locator("#simulated-google-form")).toBeVisible();
  return popup;
}

test.use({ locale: "en-US" });

test("US2-1..3: Google added to an email account signs in to the same account", async ({ page, request }) => {
  const address = newAddress("us2-email");
  await signUpByEmail(page, request, address, "Chosen Name");
  await createExercise(page, { name: "Email-side warm-up" });

  await openSignInMethods(page);
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "false");

  // Two actions: the button, then Google's own consent.
  const identity = newGoogleIdentity("us2-google");
  const popup = await openAddGoogle(page);
  await fillConsent(popup, identity);
  await popup.locator("#sim-continue").click();

  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
  await expect(page.locator("#sign-in-methods-status")).not.toBeEmpty();
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(page.locator("#sign-in-method-google-address")).toHaveText(identity.email);
  await expect(page.locator("#sign-in-method-email-address")).toHaveText(address);
  await expect(page.locator("#sign-in-method-google-add")).toHaveCount(0);

  // Sign out and sign in with Google: the same account, the chosen display name, the same content.
  await page.context().clearCookies();
  const again = await openConsent(page);
  await fillConsent(again, identity);
  await again.locator("#sim-continue").click();
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);

  await expect(page.locator(".account-menu-name")).toHaveText("Chosen Name");
  await page.goto("/exercises");
  await expect(page.getByText("Email-side warm-up").first()).toBeVisible();

  await openSignInMethods(page);
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
});

test("US2-4: leaving Google's sign-in unfinished adds nothing and says so", async ({ page, request }) => {
  await signUpByEmail(page, request, newAddress("us2-cancel"), "Chosen Name");
  await openSignInMethods(page);

  const popup = await openAddGoogle(page);
  await popup.locator("#sim-decline").click();

  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
  await expect(page.locator("#sign-in-methods-status")).not.toBeEmpty();
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "false");
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
  await expect(page.locator("#sign-in-method-google-add")).toBeVisible();
});

test("US2-5: a Google account of another Fretmonk account is refused; this one stays signed in", async ({
  browser,
  page,
  request,
}) => {
  const held = newGoogleIdentity("us2-held");
  const holder = await browser.newContext();
  try {
    await signInWithGoogle(await holder.newPage(), held);
  } finally {
    await holder.close();
  }

  const address = newAddress("us2-taken");
  await signUpByEmail(page, request, address, "Chosen Name");
  await openSignInMethods(page);

  const popup = await openAddGoogle(page);
  await fillConsent(popup, held);
  await popup.locator("#sim-continue").click();

  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
  await expect(page.locator("#sign-in-methods-error")).not.toBeEmpty();
  await expect(page.locator("#sign-in-methods-error")).not.toContainText(held.email);
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "false");
  await expect(page.locator("#sign-in-method-email-address")).toHaveText(address);
});

test("US2-6: a browser signed out when Google returns runs the usual sign-in (FR-009)", async ({ page, request }) => {
  await signUpByEmail(page, request, newAddress("us2-out"), "Chosen Name");
  await openSignInMethods(page);

  const popup = await openAddGoogle(page);
  // The session lapses while Google's page is open: the step is no longer this browser's.
  await ageSession(page, 60 * 24 * 60);
  const identity = newGoogleIdentity("us2-fallback");
  await fillConsent(popup, identity);
  await popup.locator("#sim-continue").click();

  // The usual sign-in created a new Google account; nothing was added to the email account.
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);
  await openSignInMethods(page);
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");
  await expect(page.locator("#sign-in-method-google-address")).toHaveText(identity.email);
});
