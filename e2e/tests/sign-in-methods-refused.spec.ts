import { expect, type APIRequestContext, type Browser, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { dismissWelcome, fillConsent } from "../support/auth";
import { createExercise } from "../support/exercises";
import { ageRequests, linkPathFor, newAddress, ownPlace, requestLink } from "../support/email-sign-in";
import {
  SIGN_IN_METHODS_PATH,
  addLinkPathFor,
  methodRow,
  newGoogleIdentity,
  openSignInMethods,
  requestAddEmail,
  signInWithGoogle,
} from "../support/sign-in-methods";

// 067 US4: a method that belongs to another account is refused, safely (FR-008, FR-016, SC-004).
// Account B holds a Google identity and an email address. Account A tries to add each of them; both
// accounts keep their methods, content and sessions, and A's screen shows nothing about B.

test.use({ locale: "en-US" });

const HOLDER_NAME = "Bea Holder";
const HOLDER_EXERCISE = "Holder-only warm-up";

type Holder = {
  page: Page;
  google: ReturnType<typeof newGoogleIdentity>;
  address: string;
  close: () => Promise<void>;
};

/** Account B: a Google account with an exercise and an added email address, kept open in its own browser. */
async function openHolder(browser: Browser, request: APIRequestContext, label: string): Promise<Holder> {
  const context = await browser.newContext({ locale: "en-US" });
  const page = await context.newPage();
  const google = { ...newGoogleIdentity(`${label}-google`), name: HOLDER_NAME };
  await signInWithGoogle(page, google);
  await createExercise(page, { name: HOLDER_EXERCISE });

  const address = newAddress(`${label}-held`);
  await openSignInMethods(page);
  await requestAddEmail(page, address);
  await page.goto(await addLinkPathFor(request, address));
  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");

  return { page, google, address, close: () => context.close() };
}

/** B's screen and content are the same as when it was set up, and B is still signed in. */
async function expectHolderUnchanged(holder: Holder) {
  await openSignInMethods(holder.page);
  await expect(methodRow(holder.page, "google")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(holder.page, "email")).toHaveAttribute("data-connected", "true");
  await expect(holder.page.locator("#sign-in-method-google-address")).toHaveText(holder.google.email);
  await expect(holder.page.locator("#sign-in-method-email-address")).toHaveText(holder.address);
  await holder.page.goto("/exercises");
  await expect(holder.page.getByText(HOLDER_EXERCISE).first()).toBeVisible();
}

/** Nothing in A's error region names B: no display name, no address, no content. */
async function expectNothingAboutHolder(page: Page, holder: Holder) {
  const error = page.locator("#sign-in-methods-error");
  await expect(error).not.toBeEmpty();
  await expect(error).not.toContainText(HOLDER_NAME);
  await expect(error).not.toContainText(holder.address);
  await expect(error).not.toContainText(holder.google.email);
  await expect(error).not.toContainText(HOLDER_EXERCISE);
  await expect(page.locator("body")).not.toContainText(HOLDER_NAME);
}

/** Creates an email account named `name` in `page` and leaves it on the Plan, past the welcome. */
async function signUpByEmail(page: Page, request: APIRequestContext, address: string, name: string) {
  await ownPlace(page);
  await requestLink(page, address);
  await page.goto(await linkPathFor(request, address));
  await expect(page).toHaveURL(/\/account\/name/);
  await page.locator("#display-name-input").fill(name);
  await page.locator("#display-name-save").click();
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);
}

/** Asks for an add link for `address` from A's screen and opens it. */
async function openAddLink(page: Page, request: APIRequestContext, address: string) {
  await requestAddEmail(page, address);
  await page.goto(await addLinkPathFor(request, address));
  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
}

test("US4-1,2: the address and the Google address of another account are refused", async ({
  browser,
  page,
  request,
}) => {
  const holder = await openHolder(browser, request, "us4-a");
  try {
    const mine = await signInWithGoogle(page, newGoogleIdentity("us4-mine"));
    await openSignInMethods(page);

    // B's email method.
    await ageRequests(request);
    await openAddLink(page, request, holder.address);
    await expectNothingAboutHolder(page, holder);
    await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");

    // B's Google address: the way to connect is to sign out and ask for a sign-in link.
    await ageRequests(request);
    await openSignInMethods(page);
    await openAddLink(page, request, holder.google.email);
    await expectNothingAboutHolder(page, holder);
    await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");

    // Still A's browser, with A's own method untouched.
    await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
    await expect(page.locator("#sign-in-method-google-address")).toHaveText(mine.email);

    await expectHolderUnchanged(holder);
  } finally {
    await holder.close();
  }
});

test("US4-3: the Google identity of another account is refused for an email account", async ({
  browser,
  page,
  request,
}) => {
  const holder = await openHolder(browser, request, "us4-b");
  try {
    const address = newAddress("us4-mine-email");
    await signUpByEmail(page, request, address, "Chosen Name");
    await openSignInMethods(page);

    const [popup] = await Promise.all([page.waitForEvent("popup"), page.locator("#sign-in-method-google-add").click()]);
    await expect(popup.locator("#simulated-google-form")).toBeVisible();
    await fillConsent(popup, holder.google);
    await popup.locator("#sim-continue").click();

    await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
    await expectNothingAboutHolder(page, holder);
    await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "false");
    await expect(page.locator("#sign-in-method-email-address")).toHaveText(address);

    // The browser is still A's: the holder was not signed in here.
    await page.goto("/exercises");
    await expect(page.getByText(HOLDER_EXERCISE)).toHaveCount(0);

    await expectHolderUnchanged(holder);
  } finally {
    await holder.close();
  }
});

test("US4-4: the account's own Google address is accepted as its email address", async ({ page, request }) => {
  const identity = await signInWithGoogle(page, newGoogleIdentity("us4-own"));
  await openSignInMethods(page);

  await openAddLink(page, request, identity.email);

  await expect(page.locator("#sign-in-methods-status")).not.toBeEmpty();
  await expect(page.locator("#sign-in-methods-error")).toBeEmpty();
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
  await expect(page.locator("#sign-in-method-email-address")).toHaveText(identity.email);
  await expect(page.locator("#sign-in-method-google-address")).toHaveText(identity.email);
});
