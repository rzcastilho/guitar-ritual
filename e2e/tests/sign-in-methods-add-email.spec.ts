import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { createExercise } from "../support/exercises";
import { seedNamedPlan, plansRow } from "../support/plans";
import { ageRequests, linkPathFor, newAddress, requestLink } from "../support/email-sign-in";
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

// 067 US1: a Google account adds an email address through a link and then signs in by email to the
// same account (SC-001, SC-002); the answer to "add this address" is the same for every address (SC-008).

/** The newest sign-in link sent to `address` once it differs from `previous` (the add link). */
async function newerLinkPath(request: APIRequestContext, address: string, previous: string): Promise<string> {
  let path = previous;
  await expect
    .poll(
      async () => {
        path = await linkPathFor(request, address);
        return path;
      },
      { timeout: 20_000 },
    )
    .not.toBe(previous);
  return path;
}

async function signOut(page: Page) {
  await page.context().clearCookies();
}

test("US1-1..4: an address added to a Google account signs in to the same account", async ({ page, request }) => {
  const identity = await signInWithGoogle(page, newGoogleIdentity("us1-google"));
  await createExercise(page, { name: "Kept warm-up" });
  const planName = "Kept plan";
  await seedNamedPlan(page, { name: planName });

  await openSignInMethods(page);
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "false");

  const address = newAddress("us1-added");
  await requestAddEmail(page, address);

  const addPath = await addLinkPathFor(request, address);
  await page.goto(addPath);
  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));

  await expect(page.locator("#sign-in-methods-status")).not.toBeEmpty();
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
  await expect(page.locator("#sign-in-method-email-address")).toHaveText(address);
  await expect(page.locator("#sign-in-method-google-address")).toHaveText(identity.email);

  // The link works once. A signed-in browser opening it again is sent on (spec 066, FR-018); any
  // other browser is told the link is expired or already used.
  await page.goto(addPath);
  await expect(page).toHaveURL(/\/plan$/);

  // Sign out, sign in by email: the same exercise and plan, and no second account.
  await signOut(page);
  await page.goto(addPath);
  await expect(page.locator("#email-link-expired")).toBeVisible();
  await ageRequests(request);
  await requestLink(page, address);
  await page.goto(await newerLinkPath(request, address, addPath));
  await expect(page).toHaveURL(/\/plan$/);

  await page.goto("/exercises");
  await expect(page.getByText("Kept warm-up").first()).toBeVisible();
  await page.goto("/plans");
  await expect(plansRow(page, planName)).toBeVisible();

  await openSignInMethods(page);
  await expect(methodRow(page, "google")).toHaveAttribute("data-connected", "true");
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
});

test("US1-wrong-account: the link opened while signed out is not used up", async ({ browser, page, request }) => {
  await signInWithGoogle(page, newGoogleIdentity("us1-wrong"));
  await openSignInMethods(page);
  const address = newAddress("us1-wrong-added");
  await requestAddEmail(page, address);
  const addPath = await addLinkPathFor(request, address);

  const stranger = await browser.newContext();
  try {
    const other = await stranger.newPage();
    await other.goto(addPath);
    await expect(other.locator("#email-link-wrong-account")).toBeVisible();
    await expect(other.locator("#email-link-wrong-account-sign-in")).toBeVisible();
    await expect(other.locator("body")).not.toContainText(address);
  } finally {
    await stranger.close();
  }

  await page.goto(addPath);
  await expect(page).toHaveURL(new RegExp(`${SIGN_IN_METHODS_PATH}$`));
  await expect(methodRow(page, "email")).toHaveAttribute("data-connected", "true");
});

for (const locale of ["en-US", "pt-BR"]) {
  test.describe(`neutral answer in ${locale}`, () => {
    test.use({ locale });

    test("SC-008: the answer is the same for an address held elsewhere and one that is free", async ({
      browser,
      page,
      request,
    }) => {
      const held = newAddress("us1-held");
      const holder = await browser.newContext({ locale });
      try {
        await signInWithEmail(await holder.newPage(), request, held);
      } finally {
        await holder.close();
      }

      await signInWithGoogle(page, newGoogleIdentity("us1-neutral"));
      await openSignInMethods(page);

      await requestAddEmail(page, newAddress("us1-free"));
      const free = await page.locator("#add-email-sent").innerText();

      // The place's 60-second rule is judged as if it had passed.
      await ageRequests(request);
      await requestAddEmail(page, held);
      const heldAnswer = await page.locator("#add-email-sent").innerText();

      expect(heldAnswer).toBe(free);
      expect(free.length).toBeGreaterThan(0);
    });
  });
}
