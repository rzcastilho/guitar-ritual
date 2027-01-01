import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { openShop, setTrial } from "../support/billing";

// 072 US2: the notice of the opening shows on the first visit after it, is operable from the
// keyboard, stays gone once dismissed (also after a reload) and leaves the menu line alone. The
// opening itself is `billing-launch`; here the account is given the trial the opening would have
// announced, so this spec can run beside the others with the shop open.

test.use({ locale: "en-US" });

function persona() {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `notice-${id}`, email: `notice-${id}@example.com`, name: "Notice Tester" };
}

test("a new account is not announced anything", async ({ page }) => {
  await openShop(page);
  await signIn(page, persona());
  await expect(page.locator("#trial-announcement")).toHaveCount(0);
});

test("shows on the first visit, dismisses from the keyboard and stays dismissed", async ({ page }) => {
  await openShop(page);
  await signIn(page, persona());
  await setTrial(page, "running", new Date(), { announced: true });

  await page.goto("/plan");
  const notice = page.locator("#trial-announcement");
  await expect(notice).toBeVisible();
  await expect(notice).toHaveAttribute("role", "status");
  await expect(page.locator("#trial-announcement-trial")).toContainText("end on");
  await expect(page.locator("#trial-announcement-plans")).toHaveAttribute("href", "/account/pro");

  // Keyboard: tab to the plans link and on to the dismiss button, with a visible focus ring, then Enter.
  await page.locator("#trial-announcement-plans").focus();
  await page.keyboard.press("Tab");
  const dismiss = page.locator("#trial-announcement-dismiss-button");
  await expect(dismiss).toBeFocused();
  const box = await dismiss.boundingBox();
  expect(box!.height).toBeGreaterThanOrEqual(44);
  await page.keyboard.press("Enter");

  await expect(page).toHaveURL(/\/plan$/);
  await expect(page.locator("#trial-announcement")).toHaveCount(0);
  await page.reload();
  await expect(page.locator("#trial-announcement")).toHaveCount(0);

  // The menu line stays.
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-trial")).toContainText("14 days left");
});

test("the plans link leads to the plans page", async ({ page }) => {
  await openShop(page);
  await signIn(page, persona());
  await setTrial(page, "running", new Date(), { announced: true });
  await page.goto("/plan");
  await page.locator("#trial-announcement-plans").click();
  await expect(page).toHaveURL(/\/account\/pro$/);
  await expect(page.locator("#pro-trial-note")).toBeVisible();
});
