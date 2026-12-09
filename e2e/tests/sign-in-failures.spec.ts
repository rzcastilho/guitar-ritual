import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { fillConsent, openConsent } from "../support/auth";

// US4: sign-in problems are explained and recoverable.

const notices = ["#notice-restricted", "#notice-canceled", "#notice-failed", "#notice-blocked"];

async function visibleNotices(page: Page) {
  const visible: string[] = [];
  for (const selector of notices) {
    if (await page.locator(selector).isVisible()) visible.push(selector);
  }
  return visible;
}

async function expectOnlyNotice(page: Page, selector: string) {
  await expect(page.locator(selector)).toBeVisible();
  expect(await visibleNotices(page)).toEqual([selector]);
  const region = selector === "#notice-failed" ? "#sign-in-alert" : "#sign-in-notice";
  await expect(page.locator(`${region} ${selector}`)).toBeVisible();
  await expect(page.locator(region)).toHaveAttribute("role", selector === "#notice-failed" ? "alert" : "status");
  await expect(page.locator("#sign-in-card")).not.toContainText(/access_denied|!/i);
}

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).analyze();
  expect(results.violations).toEqual([]);
}

test("US4-1: closing the popup shows the canceled notice and a retry label", async ({ page }) => {
  const popup = await openConsent(page);
  await popup.close();
  await page.bringToFront();

  await expectOnlyNotice(page, "#notice-canceled");
  await expect(page.locator("#notice-canceled .notice-icon")).toBeVisible();
  await expect(page.locator("#google-sign-in-label")).toHaveText("Tentar de novo com Google");
  await expect(page.locator("#google-sign-in")).toBeVisible();
  await expectNoViolations(page);
});

test("US4-1: declining on the consent screen shows the canceled notice", async ({ page }) => {
  const popup = await openConsent(page);
  const closed = popup.waitForEvent("close");
  await popup.locator("#sim-decline").click();
  await closed;

  await expectOnlyNotice(page, "#notice-canceled");
  await expect(page).toHaveURL(/\/sign-in(\?.*)?$/);
});

test("US4-2: a provider failure shows the failed notice", async ({ page }) => {
  const popup = await openConsent(page);
  const closed = popup.waitForEvent("close");
  await popup.locator("#sim-fail").click();
  await closed;

  await expectOnlyNotice(page, "#notice-failed");
  await expect(page.locator("#notice-failed .notice-icon")).toBeVisible();
  await expectNoViolations(page);
});

test("US4-3: a blocked popup shows the blocked notice and keeps the label", async ({ page }) => {
  await page.addInitScript(() => {
    window.open = () => null;
  });
  await page.goto("/sign-in");
  const initialLabel = await page.locator("#google-sign-in-label").textContent();

  await page.locator("#google-sign-in").focus();
  await page.locator("#google-sign-in").click();

  await expectOnlyNotice(page, "#notice-blocked");
  await expect(page.locator("#google-sign-in-label")).toHaveText(initialLabel ?? "");
  await expect(page.locator("#google-sign-in")).toBeFocused();
  await expectNoViolations(page);
});

test("US4-4: after a failure, trying again succeeds", async ({ page }) => {
  const first = await openConsent(page);
  const closed = first.waitForEvent("close");
  await first.locator("#sim-fail").click();
  await closed;
  await expectOnlyNotice(page, "#notice-failed");

  const [second] = await Promise.all([page.waitForEvent("popup"), page.locator("#google-sign-in").click()]);
  await fillConsent(second, { sub: "e2e-retry" });
  await second.locator("#sim-continue").click();

  await expect(page).toHaveURL(/\/plan$/);
});

test("clicking again with the popup open leaves no visible notice", async ({ page }) => {
  const first = await openConsent(page);
  await first.close();
  await page.bringToFront();
  await expectOnlyNotice(page, "#notice-canceled");

  await Promise.all([page.waitForEvent("popup"), page.locator("#google-sign-in").click()]);
  expect(await visibleNotices(page)).toEqual([]);
});

test("US4-4: after a cancel, trying again succeeds", async ({ page }) => {
  const first = await openConsent(page);
  const closed = first.waitForEvent("close");
  await first.locator("#sim-decline").click();
  await closed;
  await expectOnlyNotice(page, "#notice-canceled");

  const [second] = await Promise.all([page.waitForEvent("popup"), page.locator("#google-sign-in").click()]);
  await fillConsent(second, { sub: "e2e-retry-cancel" });
  await second.locator("#sim-continue").click();

  await expect(page).toHaveURL(/\/plan$/);
});

test("a tampered state is reported as failed and nobody is signed in", async ({ page }) => {
  const popup = await openConsent(page);
  const closed = popup.waitForEvent("close");
  await popup.locator("#sim-tamper-state").check();
  await popup.locator("#sim-continue").click();
  await closed;

  await expectOnlyNotice(page, "#notice-failed");
  await page.goto("/plan");
  await expect(page).toHaveURL(/\/sign-in\?return_to=/);
});

test("a reused code is reported as failed", async ({ page }) => {
  const popup = await openConsent(page);
  const closed = popup.waitForEvent("close");
  await popup.locator("#sim-reuse-code").fill("code-that-was-already-used");
  await popup.locator("#sim-continue").click();
  await closed;

  await expectOnlyNotice(page, "#notice-failed");
});

test("the popup opened as a tab falls back to the outcome in the address", async ({ page }) => {
  for (const outcome of ["canceled", "failed"]) {
    await page.goto(`/sign-in?outcome=${outcome}`);
    await expectOnlyNotice(page, `#notice-${outcome}`);
  }

  await page.goto("/sign-in?outcome=whatever");
  expect(await visibleNotices(page)).toEqual([]);
});

test("POST /__test__/sign-in-failures records failures and answers 204", async ({ page }) => {
  await page.goto("/sign-in");
  const csrf = await page.locator("meta[name='csrf-token']").getAttribute("content");

  const response = await page.request.post("/__test__/sign-in-failures", {
    form: { count: "1", category: "rejected", _csrf_token: csrf ?? "" },
  });
  expect(response.status()).toBe(204);

  const invalid = await page.request.post("/__test__/sign-in-failures", {
    form: { count: "1", category: "canceled", _csrf_token: csrf ?? "" },
  });
  expect(invalid.status()).toBe(400);
});
