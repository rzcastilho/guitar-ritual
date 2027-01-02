import { test, expect, type Page } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { launchClose, launchOpen } from "../support/billing";

// 070 US6: nothing is visible until the team opens sales. The sales test route (T063) closes and
// opens the shop; the confirmation test route sends the signed confirmations the company would.
// This spec closes the shop every other billing spec keeps open, so it runs alone and first (the
// `billing-sales-closed` project, which `billing` depends on).

async function post(page: Page, path: string, form: Record<string, string>) {
  // The CSRF token is on any page of the session but the not-found page, where a test may end.
  if ((await page.locator("meta[name='csrf-token']").count()) === 0) await page.goto("/plan");
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

const setSales = (page: Page, open: boolean) => post(page, "/__test__/sales", { open: String(open) });

test.use({ locale: "en-US" });

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await setSales(page, false);
});

test.afterEach(async ({ page }) => {
  // Leave the shop closed, as shipped.
  await setSales(page, false);
});

async function expectNotFound(page: Page, path: string) {
  const response = await page.goto(path);
  expect(response?.status()).toBe(404);
  await expect(page.locator("#continue-to-payment")).toHaveCount(0);
  await expect(page.locator("#pro-form")).toHaveCount(0);
}

test("a member meets the page of an unknown address at both buying addresses", async ({ page }) => {
  await expectNotFound(page, "/account/pro");
  await expectNotFound(page, "/account/pro?plan=yearly&brazil=1&method=pix");
  await expectNotFound(page, "/account/pro/return");
});

test("a visitor gets the same 404, not a sign-in redirect", async ({ browser }) => {
  const context = await browser.newContext({ locale: "en-US", ignoreHTTPSErrors: true });
  const page = await context.newPage();
  for (const path of ["/account/pro", "/account/pro/return?canceled=1"]) {
    const response = await page.goto(path);
    expect(response?.status()).toBe(404);
    expect(new URL(page.url()).pathname).not.toBe("/sign-in");
  }
  await context.close();
});

test("the account menu and the landing page show no trace of paid plans", async ({ page }) => {
  await page.goto("/practice");
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-panel")).toBeVisible();
  await expect(page.locator("#account-menu-pro")).toHaveCount(0);
  await expect(page.locator("#account-menu-panel a[href='/account/pro']")).toHaveCount(0);

  await page.goto("/");
  await expect(page.locator("body")).not.toContainText(/US\$\s?\d|R\$\s?[1-9]/);
  await expect(page.locator("a[href*='/account/pro']")).toHaveCount(0);
});

test("072: a new account made while closed is Pro with no trial, no plans entry and no price", async ({ page }) => {
  // signInFresh made the account in beforeEach, with the shop closed.
  await page.goto("/practice");
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-panel")).toBeVisible();
  await expect(page.locator("#account-menu-trial, #account-menu-pro, #trial-announcement")).toHaveCount(0);
  await expect(page.locator("#account-menu-panel a[href='/account/pro']")).toHaveCount(0);
  await expectNotFound(page, "/account/pro");

  await page.goto("/");
  await expect(page.locator("#landing-tiers, #landing-trial-line")).toHaveCount(0);
  await expect(page.locator("body")).not.toContainText(/US\$\s?\d|R\$\s?[1-9]/);
});

test("072: after an opening and a closing every account is Pro and nothing is visible", async ({ page }) => {
  const opened = await launchOpen(page, { by: "e2e", terms_published: true, test_purchase_passed: true });
  expect(opened.result).toBe("opened");
  await page.goto("/plan");
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-trial")).toBeVisible();

  const closed = await launchClose(page);
  expect(closed.result).toBe("closed");

  await page.goto("/plan");
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-panel")).toBeVisible();
  await expect(page.locator("#account-menu-trial, #account-menu-pro, #trial-announcement")).toHaveCount(0);
  await expectNotFound(page, "/account/pro");
  await page.goto("/");
  await expect(page.locator("#landing-tiers")).toHaveCount(0);
});

test("opening sales makes the entry and the page appear on reload, with no release", async ({ page }) => {
  await setSales(page, true);

  await page.goto("/practice");
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-pro")).toBeVisible();
  await expect(page.locator("#account-menu-pro")).toHaveAttribute("href", "/account/pro");

  await page.locator("#account-menu-pro").click();
  await expect(page).toHaveURL(/\/account\/pro$/);
  await expect(page.locator("#pro-comparison")).toBeVisible();

  await setSales(page, false);
  await page.reload();
  await expect(page.locator("#pro-form")).toHaveCount(0);
});

test("a visitor's choice survives sign-in once sales are open", async ({ browser, page }) => {
  await setSales(page, true);

  const context = await browser.newContext({ locale: "en-US", ignoreHTTPSErrors: true });
  const visitor = await context.newPage();
  await visitor.goto("/account/pro?plan=yearly&brazil=1&method=pix");

  const signIn = new URL(visitor.url());
  expect(signIn.pathname).toBe("/sign-in");
  const returnTo = new URL(signIn.searchParams.get("return_to") ?? "", signIn.origin);
  expect(returnTo.pathname).toBe("/account/pro");
  expect(returnTo.searchParams.get("plan")).toBe("yearly");
  expect(returnTo.searchParams.get("brazil")).toBe("1");
  expect(returnTo.searchParams.get("method")).toBe("pix");
  await context.close();
});

test("a confirmation already on its way is still honoured after sales close", async ({ page }) => {
  await setSales(page, true);
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//);
  await page.locator("#sim-leave").click();
  const id = new URL(page.url()).searchParams.get("purchase");
  expect(id).toBeTruthy();

  await setSales(page, false);
  await post(page, "/__test__/payments/confirm", { purchase_id: id as string, kind: "paid" });

  // The buying address is still unknown, yet the account is Pro: the menu entry stays away and
  // practice is open to Pro material.
  await expectNotFound(page, `/account/pro/return?purchase=${id}`);
  await setSales(page, true);
  await page.goto("/account/pro");
  await expect(page.locator("#current-plan")).toBeVisible();
  await expect(page.locator("#continue-to-payment")).toHaveCount(0);
});

// 071 US1: the Subscription screen follows FR-001. A never-paid account finds nothing while sales
// are closed; an account that paid keeps its screen, its menu entry and its receipts.
test("071: never paid with sales closed, the screen is unknown and the menu has no entry", async ({ page }) => {
  await expectNotFound(page, "/account/subscription");
  await expectNotFound(page, "/account/subscription/card/return?canceled=1");

  await page.goto("/practice");
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-subscription")).toHaveCount(0);
  await expect(page.locator("#account-menu-pro")).toHaveCount(0);
});

test("071: an account that paid keeps the screen and the receipts while sales are closed", async ({ page }) => {
  await setSales(page, true);
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//);
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });

  await setSales(page, false);
  await page.goto("/account/subscription");
  await expect(page.locator("#subscription-summary")).toBeVisible();
  await expect(page.locator("#buy-another-period")).toHaveCount(0);

  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-subscription")).toBeVisible();
  await expect(page.locator("#account-menu-pro")).toHaveCount(0);
  await page.keyboard.press("Escape");

  await page.locator("[id^='receipt-link-']").first().click();
  await expect(page.locator("#receipt")).toBeVisible();
});

// 071 US2: cancelling is not tied to the shop: with sales closed an account that paid still cancels
// in two presses and undoes it (FR-017).
test("071: cancel and undo work while sales are closed", async ({ page }) => {
  await setSales(page, true);
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//);
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });

  await setSales(page, false);
  await page.goto("/account/subscription");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#cancel-subscription").click();
  await page.locator("#confirm-cancel").click();
  await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "cancelled");

  await page.locator("#undo-cancel").click();
  await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
});
