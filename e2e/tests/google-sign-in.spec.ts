import { test, expect } from "@playwright/test";
import { dismissWelcome, fillConsent, openConsent, signIn } from "../support/auth";

// US1: first sign-in with Google through the popup and landing on the Plan.

test("US1-1: the popup sign-in lands on the Plan without a manual reload", async ({ page }) => {
  const popup = await openConsent(page);
  const closed = popup.waitForEvent("close");

  await popup.locator("#sim-continue").click();

  await expect(page).toHaveURL(/\/plan$/);
  await closed;
  // A first sign-in plays the welcome over the page; on a slow machine it outlasts the wait below.
  await dismissWelcome(page);
  await expect(page.locator("main h1")).toBeVisible();
});

test("US1: pressing the button twice keeps one popup", async ({ page }) => {
  const popup = await openConsent(page);
  await page.bringToFront();
  await page.locator("#google-sign-in").click();

  expect(page.context().pages().filter((candidate) => candidate !== page)).toEqual([popup]);
});

test("US1-3/4: signing in again goes to the Plan with the same account", async ({ page, context }) => {
  await signIn(page, { sub: "e2e-repeat", name: "First Name", email: "repeat@example.test" });
  await context.clearCookies();

  await signIn(page, { sub: "e2e-repeat", name: "Second Name", email: "repeat@example.test" });
  await expect(page.locator("main h1")).toBeVisible();
});

test("a signed-in visitor opening the sign-in address goes to the Plan", async ({ page }) => {
  await signIn(page, { sub: "e2e-redirect" });
  await page.goto("/");
  await expect(page).toHaveURL(/\/plan$/);
});

test("edge: a missing picture still signs in", async ({ page }) => {
  await signIn(page, { sub: "e2e-no-picture", omit: ["picture"] });
});

test("edge: an insecure picture still signs in", async ({ page }) => {
  await signIn(page, { sub: "e2e-http-picture", picture: "http://example.test/ana.png" });
});

test("edge: a missing name still signs in", async ({ page }) => {
  await signIn(page, { sub: "e2e-no-name", omit: ["name"] });
});

// The account menu (#account-name, #account-photo-placeholder) arrives with the account menu story.
test.fixme("edge: a missing name shows a non-empty default that is not the email", async ({ page }) => {
  await signIn(page, { sub: "e2e-no-name-menu", email: "hidden@example.test", omit: ["name"] });
  const name = page.locator("#account-name");
  await expect(name).not.toBeEmpty();
  await expect(name).not.toHaveText("hidden@example.test");
});

test("edge: a missing email does not sign in and offers a retry", async ({ page }) => {
  const popup = await openConsent(page);
  await fillConsent(popup, { sub: "e2e-no-email", omit: ["email"] });
  const closed = popup.waitForEvent("close");
  await popup.locator("#sim-continue").click();
  await closed;

  await expect(page).toHaveURL(/\/sign-in$/);
  await expect(page.locator("#google-sign-in-label")).toHaveText(
    (await page.locator("#google-sign-in").getAttribute("data-label-retry")) ?? "",
  );

  await page.goto("/plan");
  await expect(page).toHaveURL(/\/sign-in\?return_to=%2Fplan$/);
});
