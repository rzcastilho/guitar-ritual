import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { newAddress } from "../support/email-sign-in";
import {
  SIGN_IN_METHODS_PATH,
  addLinkPathFor,
  failNotices,
  methodRow,
  newGoogleIdentity,
  noticesFor,
  openSignInMethods,
  requestAddEmail,
  signInWithGoogle,
  waitForNotices,
} from "../support/sign-in-methods";

// 067 US6: every addition and removal sends one notice per distinct known address, never to the address
// just added, never blocking the change, and never saying more than the contract allows.

test.use({ locale: "en-US" });

/** Signs in with Google and adds `added` by link; leaves the page on the screen with both methods. */
async function addEmail(page: Page, request: APIRequestContext, added: string) {
  await openSignInMethods(page);
  await requestAddEmail(page, added);
  await page.goto(await addLinkPathFor(request, added.toLowerCase()));
  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
}

/** Every URL in `text`, the host removed: the only paths a notice may link to. */
function pathsIn(text: string): string[] {
  return [...text.matchAll(/https?:\/\/[^\s"<>)]+/g)].map((match) => new URL(match[0]).pathname);
}

test("US6-1: adding an email tells the Google address once, with the contents, and not the added one", async ({
  page,
  request,
}) => {
  const google = newGoogleIdentity("us6-google");
  const added = newAddress("us6-added");
  await signInWithGoogle(page, google);
  await addEmail(page, request, added);

  const [notice] = await waitForNotices(request, google.email);
  expect(notice.subject).toBe("A sign-in method was added to your Fretmonk account");
  expect(notice.text).toContain(`Email sign-in (${added}) was added to your account on`);
  // Scenario 6: the time is labelled, the review place is named, nothing acts or signs in.
  expect(notice.text).toMatch(/\d{2}:\d{2} UTC/);
  expect(notice.text).toContain("open Sign-in methods in your account menu");
  expect(pathsIn(notice.text).sort()).toEqual(["/privacy", "/terms"]);
  expect(notice.text).not.toContain("/auth/");

  expect(await noticesFor(request, google.email)).toHaveLength(1);
  expect(await noticesFor(request, added)).toHaveLength(0);
});

test("US6-2: removing the email tells the Google address and the removed one", async ({ page, request }) => {
  const google = newGoogleIdentity("us6-remove-google");
  const added = newAddress("us6-remove-added");
  await signInWithGoogle(page, google);
  await addEmail(page, request, added);
  await waitForNotices(request, google.email, 1);

  await page.locator("#sign-in-method-email-remove").click();
  await page.locator("#remove-method-confirm").click();
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");

  const [toAdded] = await waitForNotices(request, added);
  expect(toAdded.subject).toBe("A sign-in method was removed from your Fretmonk account");
  expect(toAdded.text).toContain(`Email sign-in (${added}) was removed from your account on`);
  expect(toAdded.text).toMatch(/\d{2}:\d{2} UTC/);

  const toGoogle = await waitForNotices(request, google.email, 2);
  expect(toGoogle.map((message) => message.subject)).toContain(toAdded.subject);
  expect(toGoogle).toHaveLength(2);
});

test("US6-3: one address in two letter cases is told once", async ({ page, request }) => {
  const google = newGoogleIdentity("us6-case");
  await signInWithGoogle(page, google);
  // The account's own Google address, typed in capitals: accepted, and nobody to tell (scenario 4).
  await addEmail(page, request, google.email.toUpperCase());
  expect(await noticesFor(request, google.email)).toHaveLength(0);

  await page.locator("#sign-in-method-email-remove").click();
  await page.locator("#remove-method-confirm").click();
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");

  await waitForNotices(request, google.email, 1);
  expect(await noticesFor(request, google.email)).toHaveLength(1);
});

test("US6-4: a change with nobody else to tell still takes effect and sends nothing", async ({ page, request }) => {
  const google = newGoogleIdentity("us6-nobody");
  await signInWithGoogle(page, google);
  await addEmail(page, request, google.email);

  await expect(page.locator("#sign-in-methods-status")).not.toBeEmpty();
  expect(await noticesFor(request, google.email)).toHaveLength(0);
});

test("US6-5: when the notices cannot be sent the change still takes effect and no delivery is claimed", async ({
  page,
  request,
}) => {
  const google = newGoogleIdentity("us6-fail");
  const added = newAddress("us6-fail-added");
  await signInWithGoogle(page, google);
  await openSignInMethods(page);
  await requestAddEmail(page, added);
  const link = await addLinkPathFor(request, added);

  await failNotices(request);
  try {
    await page.goto(link);
    await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
    await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");

    const status = page.locator("#sign-in-methods-status");
    await expect(status).not.toBeEmpty();
    await expect(status).not.toHaveText(/message|notice|sent|delivered/i);
    expect(await noticesFor(request, google.email)).toHaveLength(0);

    // The removal goes through too.
    await page.locator("#sign-in-method-email-remove").click();
    await page.locator("#remove-method-confirm").click();
    await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");
    await expect(status).not.toHaveText(/message|notice|sent|delivered/i);
  } finally {
    const recovered = await request.post("/__test__/reminders/mailbox/recover");
    expect(recovered.status()).toBe(204);
  }
});

test.describe("in Portuguese", () => {
  test.use({ locale: "pt-BR" });

  test("US6-1/6: the notice is in the account's language and the time still ends with UTC", async ({
    page,
    request,
  }) => {
    const google = newGoogleIdentity("us6-pt");
    const added = newAddress("us6-pt-added");
    await signInWithGoogle(page, google);
    await addEmail(page, request, added);

    const [notice] = await waitForNotices(request, google.email);
    expect(notice.subject).toBe("Uma forma de entrar foi adicionada à sua conta do Fretmonk");
    expect(notice.text).toContain(`(${added}) foi adicionado`);
    expect(notice.text).toMatch(/\d{2}:\d{2} UTC/);
    expect(notice.text).toContain("abra Formas de entrar no menu da conta");
    expect(pathsIn(notice.text).sort()).toEqual(["/privacy", "/terms"]);
    expect(await noticesFor(request, added)).toHaveLength(0);
  });
});
