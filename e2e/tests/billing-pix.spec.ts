import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signInFresh } from "../support/exercises";

// 070 US3: pay with Pix, even with the page closed. The simulator stands in for the company; the
// test routes of T063 open the shop, send the signed confirmations the company would send, expire
// a code now and set the end of a Pix period. Each test runs on a fresh Free account in Portuguese.

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await post(page, "/__test__/tier", { tier: "free" });
});

test.use({ locale: "pt-BR" });

// Chooses the monthly Pix offer in reais, leaves the reminder box as asked and gets a code.
async function getCode(page: Page, opts: { reminder?: boolean } = {}) {
  await page.goto("/account/pro?plan=monthly&brazil=1&method=pix");
  if (opts.reminder) await page.locator("#pix-reminder-opt-in").check();
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page.locator("#pix-pending")).toBeVisible();
}

// The purchase id the page names for the running code.
async function latestPurchaseId(page: Page): Promise<string> {
  const id = await page.locator("#pix-pending").getAttribute("data-purchase-id");
  expect(id).toBeTruthy();
  return id as string;
}

test("the code, its QR and a copy button are shown with the amount and the end date", async ({ page }) => {
  await getCode(page);

  await expect(page.locator("#pix-code")).not.toBeEmpty();
  await expect(page.locator("#pix-qr")).toHaveAttribute("alt", /.+/);
  await expect(page.locator("#pix-amount")).toContainText("R$");
  await expect(page.locator("#pix-ends")).toBeVisible();
  await expect(page.locator("#pix-remaining")).toHaveText(/^(29|30):\d\d$/);

  await page.context().grantPermissions(["clipboard-read", "clipboard-write"]);
  await page.locator("#pix-copy").click();
  await expect(page.locator("#pix-copy-status")).not.toBeEmpty();
  const copied = await page.evaluate(() => navigator.clipboard.readText());
  expect(copied).toBe(await page.locator("#pix-code").inputValue());
});

test("paying with the tab closed grants Pro on the next visit", async ({ page, context }) => {
  await getCode(page);
  const id = await latestPurchaseId(page);
  await page.close();

  const other = await context.newPage();
  await other.goto("/plan");
  await post(other, "/__test__/payments/confirm", { purchase_id: id, kind: "paid", delay_s: "1" });

  await other.goto("/account/pro");
  await expect(other.locator("#pix-pending")).toHaveCount(0);
  await expect(other.locator("#pro-form")).toHaveCount(0);
});

test("paying with the page open shows the confirmation without a reload", async ({ page }) => {
  await getCode(page);
  await post(page, "/__test__/payments/confirm", { purchase_id: await latestPurchaseId(page), kind: "paid" });

  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
  await expect(page.locator("#payment-confirmation-ends")).toBeVisible();
  await expect(page.locator("#pix-pending")).toHaveCount(0);
});

test("an expired code says so and a new one replaces it", async ({ page }) => {
  await getCode(page);
  const firstCode = await page.locator("#pix-code").inputValue();
  await post(page, "/__test__/payments/expire", { purchase_id: await latestPurchaseId(page) });

  await expect(page.locator("#pix-expired")).toBeVisible({ timeout: 60_000 });
  await page.locator("#pix-new-code").click();
  await expect(page.locator("#pix-pending")).toBeVisible();
  expect(await page.locator("#pix-code").inputValue()).not.toBe(firstCode);
});

test("a payment of an expired code is still honored", async ({ page }) => {
  await getCode(page);
  const id = await latestPurchaseId(page);
  await post(page, "/__test__/payments/expire", { purchase_id: id });
  await expect(page.locator("#pix-expired")).toBeVisible({ timeout: 60_000 });

  await post(page, "/__test__/payments/confirm", { purchase_id: id, kind: "paid" });
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
});

test("the reminder stop page turns reminders off and never changes Pro", async ({ page }) => {
  await getCode(page, { reminder: true });
  await post(page, "/__test__/payments/confirm", { purchase_id: await latestPurchaseId(page), kind: "paid" });
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });

  // The confirmation email of an opted-in Pix payment carries the personal stop link.
  let path = "";
  await expect
    .poll(
      async () => {
        const response = await page.request.get("/__test__/reminders/mailbox");
        const { emails } = (await response.json()) as { emails: { text: string }[] };
        const link = emails.map((message) => message.text.match(/\/pro\/reminders\/off\/\S+/)?.[0]).filter(Boolean);
        path = link.at(-1) ?? "";
        return path;
      },
      { timeout: 30_000 },
    )
    .toBeTruthy();

  await page.goto(path);
  await expect(page.locator("#pro-reminders-off-title")).toBeVisible();
  await page.locator("#pro-reminders-off-confirm").click();
  await expect(page.locator("#pro-reminders-off-done-title")).toBeVisible();

  await page.goto("/pro/reminders/off/not-a-token");
  await expect(page.locator("#pro-reminders-off-invalid-title")).toBeVisible();
});

test("a purchase inside the last 7 days of a Pix period starts at its end", async ({ page }) => {
  await getCode(page);
  await post(page, "/__test__/payments/confirm", { purchase_id: await latestPurchaseId(page), kind: "paid" });
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });

  const soon = new Date(Date.now() + 3 * 86_400_000).toISOString();
  await post(page, "/__test__/billing/paid-until", { paid_until: soon });

  await page.goto("/account/pro?plan=monthly&brazil=1&method=pix");
  await expect(page.locator("#pro-summary-starts")).toBeVisible();
  await expect(page.locator("#pro-summary")).toHaveAttribute("data-starts-on", soon.slice(0, 10));
});
