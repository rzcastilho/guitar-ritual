import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signInFresh } from "../support/exercises";

// 070 US1: the plans page. Sales are opened through the sales test route (T063), the account is on
// Free, and the page is read in both languages: comparison, summaries (USD, BRL card, BRL Pix),
// the age box that gates "Continue to payment", and the choices kept in the address.

async function setSales(page: Page, open: boolean) {
  // The CSRF token is on any page of the session; the sign-in helper leaves the page on one.
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/sales", {
    form: { open: String(open), _csrf_token: csrf },
  });
  expect([200, 204]).toContain(response.status());
  if (open) await clearTrial(page);
}

// The shop stays open: the switch is shared by every billing spec, and the closed shop is the
// subject of the sales-gate spec, not of this one.
test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await setSales(page, true);
});

test.describe("in English", () => {
  test.use({ locale: "en-US" });

  test("the comparison, the free-forever line and the two offers", async ({ page }) => {
    await page.goto("/account/pro");

    await expect(page.locator("h1")).toHaveCount(1);
    await expect(page.locator("#pro-comparison")).toBeVisible();
    await expect(page.locator("#pro-free-column")).toBeVisible();
    await expect(page.locator("#pro-pro-column")).toBeVisible();
    await expect(page.locator("#pro-free-forever")).toBeVisible();
    await expect(page.locator("#plan-monthly")).toContainText("US$5");
    await expect(page.locator("#plan-yearly")).toContainText("US$39");
    await expect(page.locator("#method-choice")).toHaveCount(0);
  });

  test("the yearly summary in dollars names price, currency, period and the next charge", async ({ page }) => {
    await page.goto("/account/pro");
    await page.locator("#plan-yearly").click();

    await expect(page).toHaveURL(/plan=yearly/);
    const summary = page.locator("#pro-summary");
    await expect(summary).toHaveAttribute("data-amount", "3900");
    await expect(page.locator("#pro-summary-price")).toHaveText("US$39");
    await expect(page.locator("#pro-summary-currency")).toHaveText("US dollars");
    await expect(page.locator("#pro-summary-period")).toHaveText("One year");
    await expect(page.locator("#pro-summary-next-charge")).toBeVisible();
    await expect(page.locator("#pro-summary-ends")).toHaveCount(0);
  });

  test("Brazil switches to reais and offers Pix, which never renews", async ({ page }) => {
    await page.goto("/account/pro");
    await page.locator("#brazil-label").click();

    await expect(page).toHaveURL(/brazil=1/);
    await expect(page.locator("#pro-summary")).toHaveAttribute("data-currency", "brl");
    await expect(page.locator("#method-pix")).toBeVisible();
    await expect(page.locator("#pro-summary")).toHaveAttribute("data-renews", "true");

    await page.locator("#method-pix").click();
    await expect(page).toHaveURL(/method=pix/);
    await expect(page.locator("#pro-summary")).toHaveAttribute("data-renews", "false");
    await expect(page.locator("#pro-summary-ends")).toBeVisible();
    await expect(page.locator("#pro-summary-next-charge")).toHaveCount(0);

    const optIn = page.locator("#pix-reminder-opt-in");
    await expect(optIn).not.toBeChecked();
    await page.locator("#age-confirmed").check();
    await expect(page.locator("#continue-to-payment")).toBeEnabled();
  });

  test("the age box gates the button and says why", async ({ page }) => {
    await page.goto("/account/pro");

    const button = page.locator("#continue-to-payment");
    await expect(button).toBeDisabled();
    await expect(page.locator("#age-required-hint")).toContainText("18");

    await page.locator("#age-confirmed").check();
    await expect(button).toBeEnabled();
    await page.locator("#age-confirmed").uncheck();
    await expect(button).toBeDisabled();
  });

  test("the choice survives a reload but the age box does not", async ({ page }) => {
    await page.goto("/account/pro?plan=yearly&brazil=1&method=pix");
    await page.locator("#age-confirmed").check();
    await page.reload();

    await expect(page.locator("#plan-yearly input")).toBeChecked();
    await expect(page.locator("#method-pix input")).toBeChecked();
    await expect(page.locator("#age-confirmed")).not.toBeChecked();
    await expect(page.locator("#continue-to-payment")).toBeDisabled();
  });

  test("terms and privacy are linked next to the button", async ({ page }) => {
    await page.goto("/account/pro");

    await expect(page.locator("#pro-terms-link")).toHaveAttribute("href", "/terms");
    await expect(page.locator("#pro-privacy-link")).toHaveAttribute("href", "/privacy");
  });
});

test.describe("in Portuguese", () => {
  test.use({ locale: "pt-BR" });

  test("Brazil is preselected and the summary is in reais", async ({ page }) => {
    await page.goto("/account/pro");

    await expect(page.locator("h1")).toHaveCount(1);
    await expect(page.locator("#brazil-label input")).toBeChecked();
    await expect(page.locator("#method-choice")).toBeVisible();
    await expect(page.locator("#pro-summary")).toHaveAttribute("data-currency", "brl");
    await expect(page.locator("#pro-summary-price")).toContainText("R$");
    await expect(page.locator("#pro-summary-currency")).toHaveText("Reais");
    await expect(page.locator("#pro-terms-link")).toHaveAttribute("href", "/pt-BR/terms");
  });

  test("the Pix summary says there is no renewal and shows the end date", async ({ page }) => {
    await page.goto("/account/pro?method=pix&plan=monthly");

    await expect(page.locator("#pro-summary-ends")).toContainText("não renova");
    await expect(page.locator("#pix-reminder-opt-in")).not.toBeChecked();
    await expect(page.locator("#continue-to-payment")).toBeDisabled();
    await expect(page.locator("#age-required-hint")).toContainText("18");
  });
});
