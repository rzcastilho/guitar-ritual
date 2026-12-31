import { readFile } from "node:fs/promises";
import { expect, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { dismissWelcome } from "../support/auth";
import { newAddress } from "../support/email-sign-in";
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

// 067 US7 and US8: the screen shows the methods an account has, the account menu leads to it, and a visitor
// or an account with a pending display name is sent where it belongs first.

test.use({ locale: "en-US" });

/** Finishes the name step of a fresh email account and leaves the browser on `/plan`. */
async function nameThenWelcome(page: Page, name: string) {
  await expect(page).toHaveURL(/\/account\/name/);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#display-name-input").fill(name);
  await page.locator("#display-name-save").click();
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);
}

test("US7-1: a Google-only account shows Google with its address and date, Email as not connected", async ({
  page,
}) => {
  const identity = await signInWithGoogle(page, newGoogleIdentity("us7-google"));
  await openSignInMethods(page);

  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(page.locator("#sign-in-method-google-address")).toHaveText(identity.email);
  await expect(page.locator("#sign-in-method-google-added")).toContainText(String(new Date().getFullYear()));
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");
  await expect(page.locator("#sign-in-method-email-missing")).toBeVisible();
  await expect(page.locator("#sign-in-method-email-add")).toBeVisible();

  // The only method cannot be removed, and the screen says why.
  await expect(page.locator("#sign-in-method-google-remove")).toHaveAttribute("aria-disabled", "true");
  await expect(page.locator("#sign-in-methods-last-hint")).toBeVisible();
});

test("US7-2: an email-only account shows Email with its address, Google as not connected", async ({
  page,
  request,
}) => {
  const address = newAddress("us7-email");
  await signInWithEmail(page, request, address);
  await nameThenWelcome(page, "Ana Email");
  await openSignInMethods(page);

  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
  await expect(page.locator("#sign-in-method-email-address")).toHaveText(address);
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "false");
  await expect(page.locator("#sign-in-method-google-missing")).toBeVisible();
  await expect(page.locator("#sign-in-method-google-add")).toBeVisible();
  await expect(page.locator("#sign-in-methods-last-hint")).toBeVisible();
});

test("US7-3: an account with both methods shows both, in the order Google, Email, and the menu lists them", async ({
  page,
  request,
}) => {
  await signInWithGoogle(page, newGoogleIdentity("us7-both"));
  const address = newAddress("us7-both-added");
  await openSignInMethods(page);
  await requestAddEmail(page, address);
  await page.goto(await addLinkPathFor(request, address));
  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));

  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
  await expect(page.locator("#sign-in-methods-last-hint")).toHaveCount(0);
  await expect(page.locator("#sign-in-methods-list > li")).toHaveCount(2);
  await expect(page.locator("#sign-in-methods-list > li").first()).toHaveAttribute("id", "sign-in-method-google");

  // The original method keeps the account's own address in the menu; both are named there.
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-provider")).toHaveText("Google · Email");
});

test("US7-4: the account menu leads to the screen by keyboard", async ({ page }) => {
  await signInWithGoogle(page, newGoogleIdentity("us7-menu"));
  await expect(page.locator(".phx-connected").first()).toBeVisible();

  await page.locator("#account-menu-trigger").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#account-menu-panel")).toBeVisible();

  const link = page.locator("#account-sign-in-methods-link");
  await link.focus();
  await expect(link).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
  await expect(page.locator("#sign-in-methods-title")).toBeVisible();
});

test("US7-5: a signed-out visit goes to sign-in with the restricted-area notice", async ({ page }) => {
  await page.goto(SIGN_IN_METHODS_PATH);
  await expect(page).toHaveURL(/\/sign-in/);
  await expect(page.locator("#notice-restricted")).toBeVisible();
});

test("US7-5: an email account without a name is sent to the name step first", async ({ page, request }) => {
  await signInWithEmail(page, request, newAddress("us7-name"));
  await expect(page).toHaveURL(/\/account\/name/);

  await page.goto(SIGN_IN_METHODS_PATH);
  await expect(page).toHaveURL(/\/account\/name/);
  await expect(page.locator("#display-name-form")).toBeVisible();
});

/** Gives `identity`'s account the address `address` as its second method, ending on the screen. */
async function addEmailMethod(page: Page, request: Parameters<typeof addLinkPathFor>[0], address: string) {
  await openSignInMethods(page);
  await requestAddEmail(page, address);
  await page.goto(await addLinkPathFor(request, address));
  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
}

test("US8-1: deleting an account with both methods frees each one to start a new, empty account", async ({
  page,
  request,
}) => {
  const identity = await signInWithGoogle(page, newGoogleIdentity("us8-delete"));
  const address = newAddress("us8-delete-added");
  await addEmailMethod(page, request, address);

  await page.goto("/account/delete");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#account-delete-confirmation").fill("DELETE");
  await expect(page.locator("#account-delete-submit")).toBeEnabled();
  await page.locator("#account-delete-submit").click();
  await expect(page).toHaveURL(/\/sign-in$/);
  await expect(page.locator("#notice-account-deleted")).toBeVisible();

  // The Google method opens a new account that holds only Google.
  await signInWithGoogle(page, identity);
  await openSignInMethods(page);
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");

  // The address opens another new account, which has no name yet.
  await page.context().clearCookies();
  await signInWithEmail(page, request, address);
  await expect(page).toHaveURL(/\/account\/name/);
  await expect(page.locator("#display-name-form")).toBeVisible();
});

test("US8-2: the export lists both methods with their dates and no provider identity", async ({ page, request }) => {
  const identity = await signInWithGoogle(page, newGoogleIdentity("us8-export"));
  const address = newAddress("us8-export-added");
  await addEmailMethod(page, request, address);

  await page.goto("/account/export");
  await expect(page.locator(".phx-connected")).toBeVisible();
  const [download] = await Promise.all([
    page.waitForEvent("download"),
    page.locator("#data-export-submit").click(),
  ]);
  const text = await readFile((await download.path())!, "utf8");
  const doc = JSON.parse(text) as {
    account: { sign_in_methods: { kind: string; email: string; added_at: string }[] } & Record<string, unknown>;
  };

  const methods = doc.account.sign_in_methods;
  expect(methods.map((m) => [m.kind, m.email])).toEqual([
    ["google", identity.email],
    ["email", address],
  ]);
  for (const method of methods) expect(method.added_at).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/);
  expect(doc.account).not.toHaveProperty("sign_in_provider");
  expect(text).not.toContain(identity.sub);
});
