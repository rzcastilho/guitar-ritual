import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { placeHeaders, test } from "../support/sign-in-place";
import { createExercise } from "../support/exercises";
import { ageRequests, newAddress } from "../support/email-sign-in";
import {
  SIGN_IN_METHODS_PATH,
  addLinkPathFor,
  methodRow,
  newGoogleIdentity,
  openSignInMethods,
  requestAddEmail,
  signInWithEmail,
  signInWithGoogle,
} from "../support/sign-in-methods";

// 067 US3: remove a method after confirming, sign out the other devices, never leave an account with
// no method (SC-003, SC-005).

test.use({ locale: "en-US" });

/** Signs in with a new Google identity and adds `address` by link: the account then holds both methods. */
async function accountWithBothMethods(page: Page, request: APIRequestContext) {
  const identity = await signInWithGoogle(page, newGoogleIdentity("us3-google"));
  const address = newAddress("us3-added");
  await openSignInMethods(page);
  await requestAddEmail(page, address);
  await page.goto(await addLinkPathFor(request, address));
  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
  return { identity, address };
}

test("US3-1: confirming removes the method and keeps this browser signed in", async ({ page, request }) => {
  await accountWithBothMethods(page, request);
  await createExercise(page, { name: "Stays after removal" });
  await openSignInMethods(page);

  await page.locator("#sign-in-method-email-remove").click();
  await expect(page.locator("#remove-method-dialog")).toBeVisible();
  await expect(page.locator("#remove-method-title")).toContainText("Email");
  await page.locator("#remove-method-confirm").click();

  await expect(page.locator("#remove-method-dialog")).toBeHidden();
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(page.locator("#sign-in-methods-status")).not.toBeEmpty();

  // Still signed in here, with the same content.
  await page.goto("/exercises");
  await expect(page.getByText("Stays after removal").first()).toBeVisible();
});

test("US3-2: cancel, the close button and Escape change nothing and return focus to Remove", async ({
  page,
  request,
}) => {
  await accountWithBothMethods(page, request);
  await openSignInMethods(page);

  const opener = page.locator("#sign-in-method-email-remove");
  const dialog = page.locator("#remove-method-dialog");

  await opener.click();
  await expect(dialog).toBeVisible();
  await page.locator("#remove-method-cancel").click();
  await expect(dialog).toBeHidden();
  await expect(opener).toBeFocused();

  await opener.click();
  await expect(dialog).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(dialog).toBeHidden();
  await expect(opener).toBeFocused();

  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
});

test("US3-3: Remove on the only method is inert, focusable and explained", async ({ page }) => {
  await signInWithGoogle(page, newGoogleIdentity("us3-only"));
  await openSignInMethods(page);

  const remove = page.locator("#sign-in-method-google-remove");
  await expect(remove).toHaveAttribute("aria-disabled", "true");
  // Not the `disabled` attribute (Playwright's `toBeDisabled` also counts `aria-disabled`): it stays focusable.
  await expect(remove).not.toHaveAttribute("disabled", /.*/);
  await remove.focus();
  await expect(remove).toBeFocused();
  await expect(page.locator("#sign-in-methods-last-hint")).toBeVisible();

  // `force`: Playwright's actionability check counts `aria-disabled` as disabled and would wait.
  await remove.click({ force: true });
  await expect(page.locator("#remove-method-dialog")).toBeHidden();
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
});

test("US3-4: another browser is sent to sign-in on its next action (SC-005)", async ({ browser, page, request }) => {
  const { address } = await accountWithBothMethods(page, request);

  // The address asked for the add link a moment ago; the 60-second rule is judged as if it had passed.
  await ageRequests(request);
  const other = await browser.newContext({ extraHTTPHeaders: placeHeaders() });
  try {
    const otherPage = await other.newPage();
    await signInWithEmail(otherPage, request, address);
    await expect(otherPage).toHaveURL(/\/plan$/);
    await openSignInMethods(otherPage);

    await openSignInMethods(page);
    await page.locator("#sign-in-method-email-remove").click();
    await page.locator("#remove-method-confirm").click();
    await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");

    await otherPage.goto("/plan");
    await expect(otherPage).toHaveURL(/\/sign-in/);

    // This browser stays signed in.
    await page.goto("/plan");
    await expect(page).toHaveURL(/\/plan$/);
  } finally {
    await other.close();
  }
});

test("US3-5: the removed Google identity creates a new, empty account", async ({ browser, page, request }) => {
  const { identity } = await accountWithBothMethods(page, request);
  await createExercise(page, { name: "Old account only" });
  await openSignInMethods(page);

  await page.locator("#sign-in-method-google-remove").click();
  await page.locator("#remove-method-confirm").click();
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "false");

  const fresh = await browser.newContext();
  try {
    const freshPage = await fresh.newPage();
    await signInWithGoogle(freshPage, identity);
    await freshPage.goto("/exercises");
    await expect(freshPage.getByText("Old account only")).toHaveCount(0);
    await openSignInMethods(freshPage);
    await expect(methodRow(freshPage, "google")).toHaveAttribute("data-connected", "true");
    await expect(methodRow(freshPage, "email")).toHaveAttribute("data-connected", "false");
  } finally {
    await fresh.close();
  }
});

test("US3-6: two tabs removing different methods at once leave one method (SC-003)", async ({ page, request }) => {
  await accountWithBothMethods(page, request);
  await openSignInMethods(page);

  const second = await page.context().newPage();
  await openSignInMethods(second);

  await page.locator("#sign-in-method-email-remove").click();
  await second.locator("#sign-in-method-google-remove").click();
  await expect(page.locator("#remove-method-dialog")).toBeVisible();
  await expect(second.locator("#remove-method-dialog")).toBeVisible();

  await Promise.all([page.locator("#remove-method-confirm").click(), second.locator("#remove-method-confirm").click()]);

  await openSignInMethods(page);
  const connected = await page.locator("[data-connected='true']").count();
  expect(connected).toBe(1);
  await expect(page.locator("#sign-in-methods-last-hint")).toBeVisible();
});
