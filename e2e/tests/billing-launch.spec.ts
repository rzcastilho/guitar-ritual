import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { launchClose, launchOpen, setCancelInProduct } from "../support/billing";

// 072 US2: the team opens Pro with one deliberate action, run outside the product. Closed shop first:
// the account signs in, nothing about Pro shows; the action refuses with named reasons and changes
// nothing; with everything in place it opens, every existing account has a trial, and the next visit
// shows the menu line and the announcement without a new release. Running it again changes nothing.
// Runs alone (`billing-sales-closed` project): the shop is closed when it starts and when it ends.

test.use({ locale: "en-US" });
test.describe.configure({ mode: "serial" });

function persona() {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `launch-${id}`, email: `launch-${id}@example.com`, name: "Launch Tester" };
}

test("refuses, opens, is idempotent, and closes again", async ({ page }) => {
  // Start closed: the account exists but has no trial and no trace of Pro.
  await page.goto("/sign-in");
  await launchClose(page);
  await signIn(page, persona());

  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-trial, #account-menu-pro, #trial-announcement")).toHaveCount(0);
  expect((await page.request.get("/account/pro")).status()).toBe(404);

  // Refused: a missing statement, and then a missing capability. Nothing changes.
  const refusedStatement = await launchOpen(page, { by: "Ana", terms_published: false, test_purchase_passed: true });
  expect(refusedStatement).toEqual({ result: "refused", missing: ["terms_statement"] });

  await setCancelInProduct(page, false);
  try {
    const refusedBoth = await launchOpen(page, { by: "Ana", terms_published: true, test_purchase_passed: false });
    expect(refusedBoth).toEqual({ result: "refused", missing: ["cancel_in_product", "test_purchase_statement"] });
  } finally {
    await setCancelInProduct(page, true);
  }
  await page.reload();
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-trial, #trial-announcement")).toHaveCount(0);

  // Opened: one action, every existing account gets a trial and one announcement.
  const opened = await launchOpen(page, { by: "Ana", terms_published: true, test_purchase_passed: true });
  expect(opened.result).toBe("opened");
  expect(opened.info.trials_granted).toBeGreaterThanOrEqual(1);
  expect(opened.info.announcements_enqueued).toBeGreaterThanOrEqual(1);

  // The next reload shows it, with no new release.
  await page.goto("/plan");
  await expect(page.locator("#trial-announcement")).toBeVisible();
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-trial")).toContainText("14 days left");

  // Again: nothing changes, nothing is sent twice.
  const again = await launchOpen(page, { by: "Ana", terms_published: true, test_purchase_passed: true });
  expect(again.result).toBe("already_open");
  expect(again.info.trials_granted).toBe(0);
  expect(again.info.announcements_enqueued).toBe(0);

  // Closed again: the menu line and the plans page go away.
  const closed = await launchClose(page);
  expect(closed.result).toBe("closed");
  await page.goto("/plan");
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-trial, #account-menu-pro, #trial-announcement")).toHaveCount(0);
  expect((await page.request.get("/account/pro")).status()).toBe(404);

  // Opened again: the days left are exactly those of the closing, and nothing is announced twice.
  const reopened = await launchOpen(page, { by: "Ana", terms_published: true, test_purchase_passed: true });
  expect(reopened.result).toBe("opened");
  expect(reopened.info.kind).toBe("reopen");
  expect(reopened.info.trials_resumed).toBeGreaterThanOrEqual(1);
  expect(reopened.info.announcements_enqueued).toBe(0);
  await page.goto("/plan");
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-trial")).toContainText("14 days left");

  // Leave the shop closed, as shipped.
  await launchClose(page);
});
