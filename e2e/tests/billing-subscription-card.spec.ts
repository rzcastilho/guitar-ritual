import { test, expect, type Page } from "@playwright/test";
import { clearTrial } from "../support/billing";
import { signIn } from "../support/auth";

// 071 US5: the card is changed on the payment company's own page; the result is applied from the
// company's confirmation even if the owner never comes back, and no card data reaches the product.
// The simulator stands in for the company (its setup page, and `/__test__/billing/card-change` for
// the owner who never returns). Sales stay open in this spec; each test runs on a fresh account.

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

let email = "";

test.beforeEach(async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  email = `card-${id}@example.com`;
  await signIn(page, { sub: `card-${id}`, email, name: "Card Tester" });
  await post(page, "/__test__/sales", { open: "true" });
  await clearTrial(page);
  await post(page, "/__test__/tier", { tier: "free" });
});

async function subscribe(page: Page) {
  await page.goto("/account/pro?plan=monthly&brazil=0");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#age-confirmed").check();
  await page.locator("#continue-to-payment").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\//, { timeout: 20_000 });
  await page.locator("#sim-pay").click();
  await expect(page.locator("#payment-confirmation")).toBeVisible({ timeout: 60_000 });
  await page.goto("/account/subscription");
  await expect(page.locator(".phx-connected")).toBeVisible();
}

async function emails(page: Page): Promise<Record<string, number>> {
  const response = await page.request.get(`/__test__/billing/emails?email=${encodeURIComponent(email)}`);
  expect(response.status()).toBe(200);
  return (await response.json()).emails;
}

// The press sends the owner to the company's page; its session reference is in the address.
async function openCompanyPage(page: Page): Promise<string> {
  await page.locator("#change-card").click();
  await expect(page).toHaveURL(/\/__simulated_payments\/checkout\/cs_setup_sim_/);
  return new URL(page.url()).pathname.split("/").pop() ?? "";
}

test.describe("English", () => {
  test.use({ locale: "en-US" });

  test("an accepted card: the short form changes, one email, nothing else is stored", async ({ page }) => {
    await subscribe(page);
    // The simulated first payment carries no card: the screen says only "Card" until one is known.
    await expect(page.locator("#subscription-method")).toHaveText("Card");

    await openCompanyPage(page);
    await page.locator("#sim-last4").fill("1881");
    await page.locator("#sim-pay").click();

    await expect(page).toHaveURL(/\/account\/subscription\/card\/return\?session_id=cs_setup_sim_/);
    await expect(page.locator("#subscription-result")).toHaveAttribute("data-result", "card_changed", {
      timeout: 30_000,
    });
    await expect(page.locator("#subscription-method")).toContainText("1881");
    await expect(page.locator("#subscription-method")).not.toHaveText("Card");
    await expect.poll(async () => (await emails(page)).card_changed ?? 0).toBe(1);

    // The new card shows after a reload too, and the page holds no card number.
    await page.reload();
    await expect(page.locator("#subscription-method")).toContainText("1881");
    expect(await page.locator("#subscription").innerText()).not.toMatch(/\d{8,}/);
  });

  test("a refused card changes nothing and says so", async ({ page }) => {
    await subscribe(page);

    await openCompanyPage(page);
    await page.locator("#sim-refuse").click();

    await expect(page.locator("#subscription-result")).toHaveAttribute("data-result", "card_not_changed", {
      timeout: 30_000,
    });
    await expect(page.locator("#subscription-method")).toHaveText("Card");
    expect((await emails(page)).card_changed ?? 0).toBe(0);
  });

  test("leaving the company's page changes nothing and says so", async ({ page }) => {
    await subscribe(page);

    await openCompanyPage(page);
    await page.locator("#sim-leave").click();

    await expect(page).toHaveURL(/\/account\/subscription\/card\/return\?canceled=1/);
    await expect(page.locator("#subscription-result")).toHaveAttribute("data-result", "card_not_changed");
    await expect(page.locator("#subscription-method")).toHaveText("Card");
    expect((await emails(page)).card_changed ?? 0).toBe(0);
  });

  test("an owner who never returns still gets the new card, once", async ({ page }) => {
    await subscribe(page);

    const session = await openCompanyPage(page);
    // The company confirms; the owner closes the tab and never comes back to the return address.
    await post(page, "/__test__/billing/card-change", { session_ref: session, outcome: "accepted", last4: "0005" });
    await page.goto("/account/subscription");

    await expect(page.locator("#subscription-method")).toContainText("0005", { timeout: 30_000 });
    await expect.poll(async () => (await emails(page)).card_changed ?? 0).toBe(1);

    // The same confirmation again changes and tells nothing more.
    await post(page, "/__test__/billing/card-change", { session_ref: session, outcome: "accepted", last4: "0005" });
    await page.reload();
    await expect(page.locator("#subscription-method")).toContainText("0005");
    expect((await emails(page)).card_changed).toBe(1);
  });

  test("changing the card during a grace keeps the grace until the company's retry pays", async ({ page }) => {
    await subscribe(page);
    await post(page, "/__test__/billing/renewal-failed", { email });
    await expect(page.locator("#subscription-grace")).toBeVisible({ timeout: 30_000 });

    await page.locator("#subscription-grace #change-card").click();
    await expect(page).toHaveURL(/\/__simulated_payments\/checkout\/cs_setup_sim_/);
    await page.locator("#sim-last4").fill("1881");
    await page.locator("#sim-pay").click();

    await expect(page.locator("#subscription-result")).toHaveAttribute("data-result", "card_changed", {
      timeout: 30_000,
    });
    await expect(page.locator("#subscription-method")).toContainText("1881");
    await expect(page.locator("#subscription-grace")).toBeVisible();

    // The company's retry with the new card succeeds: the grace closes without a new notice.
    await post(page, "/__test__/billing/renewal-paid", { email });
    await expect(page.locator("#subscription-grace")).toHaveCount(0, { timeout: 30_000 });
    await expect(page.locator("#subscription-summary")).toHaveAttribute("data-state", "active");
    expect((await emails(page)).card_changed).toBe(1);
  });
});

test.describe("Português", () => {
  test.use({ locale: "pt-BR" });

  test("o cartão trocado aparece na tela e o resultado fala em português", async ({ page }) => {
    await subscribe(page);

    await openCompanyPage(page);
    await page.locator("#sim-last4").fill("1881");
    await page.locator("#sim-pay").click();

    await expect(page.locator("#subscription-result")).toHaveAttribute("data-result", "card_changed", {
      timeout: 30_000,
    });
    await expect(page.locator("#subscription-result")).toContainText("Cartão trocado");
    await expect(page.locator("#subscription-method")).toContainText("1881");
  });
});
