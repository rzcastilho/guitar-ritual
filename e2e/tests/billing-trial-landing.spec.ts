import { test, expect } from "@playwright/test";
import { openShop } from "../support/billing";
import { signInFresh } from "../support/exercises";

// 072 US6: with the shop open the landing page shows Free and Pro, the four prices, the trial line and
// the terms and privacy links, and the price answer of the FAQ says the same. The prices are those of
// the plans page (one source, FR-030). The shop stays open: the switch is shared by every billing
// spec, and the closed wording is the subject of `landing-honest-free` and `billing-sales-closed`.

const languages = [
  {
    name: "English",
    locale: "en-US",
    path: "/",
    terms: "/terms",
    privacy: "/privacy",
    prices: { usdMonthly: "US$5", usdYearly: "US$39", brlMonthly: "R$ 19.90", brlYearly: "R$ 149" },
    trial: "14 days of Pro, no card asked",
    startFree: "Start free",
  },
  {
    name: "Portuguese",
    locale: "pt-BR",
    path: "/pt-BR",
    terms: "/pt-BR/terms",
    privacy: "/pt-BR/privacy",
    prices: { usdMonthly: "US$5", usdYearly: "US$39", brlMonthly: "R$ 19,90", brlYearly: "R$ 149" },
    trial: "14 dias de Pro, sem pedir cartão",
    startFree: "Começar grátis",
  },
] as const;

for (const language of languages) {
  test.describe(language.name, () => {
    test.use({ locale: language.locale });

    test.beforeEach(async ({ page }) => {
      await page.emulateMedia({ reducedMotion: "reduce" });
      await page.setViewportSize({ width: 1440, height: 900 });
      await openShop(page);
      await page.goto(language.path);
    });

    test("shows Free and Pro, the four prices and the trial line", async ({ page }) => {
      await expect(page.locator("#landing-tiers")).toBeVisible();
      await expect(page.locator("#landing-tier-free")).toBeVisible();
      await expect(page.locator("#landing-tier-pro")).toBeVisible();
      await expect(page.locator("#landing-trial-line")).toHaveText(language.trial);

      await expect(page.locator("#landing-price-usd-monthly")).toHaveText(language.prices.usdMonthly);
      await expect(page.locator("#landing-price-usd-yearly")).toHaveText(language.prices.usdYearly);
      await expect(page.locator("#landing-price-brl-monthly")).toHaveText(language.prices.brlMonthly);
      await expect(page.locator("#landing-price-brl-yearly")).toHaveText(language.prices.brlYearly);

      // Start free stays the one way in: the top bar's button shows once the hero has scrolled away.
      await page.locator("#features").scrollIntoViewIfNeeded();
      await expect(page.locator("#landing-start-free")).toBeVisible();
      await expect(page.locator("#landing-start-free")).toHaveText(language.startFree);
    });

    test("the terms and privacy links are reachable", async ({ page }) => {
      await expect(page.locator("#landing-terms-link")).toHaveAttribute("href", language.terms);
      await expect(page.locator("#landing-privacy-link")).toHaveAttribute("href", language.privacy);

      await page.locator("#landing-terms-link").click();
      await expect(page).toHaveURL(new RegExp(`${language.terms}$`));
      await expect(page.locator("#terms-paid-features")).toBeVisible();
    });

    test("the price answer states the prices and the trial, and makes no free-of-charge claim", async ({ page }) => {
      const question = page.locator("#landing-faq-price");
      await question.locator("summary").click();
      await expect(question).toHaveAttribute("open", "");

      const answer = question.locator("p");
      await expect(answer).toContainText(language.prices.usdMonthly);
      await expect(answer).toContainText(language.prices.usdYearly);
      await expect(answer).toContainText(language.prices.brlMonthly);
      await expect(answer).toContainText(language.prices.brlYearly);
      await expect(answer).toContainText("14");
      await expect(answer).not.toContainText(/may come later|podem vir depois|nothing is paid|nada é pago/i);
    });
  });
}

test("the landing prices are the prices of the plans page", async ({ page, browser }) => {
  await openShop(page);
  await page.goto("/");
  const monthly = (await page.locator("#landing-price-usd-monthly").textContent())?.trim() ?? "";
  const yearly = (await page.locator("#landing-price-usd-yearly").textContent())?.trim() ?? "";

  const context = await browser.newContext({ locale: "en-US" });
  const signedIn = await context.newPage();
  try {
    await signInFresh(signedIn);
    await signedIn.goto("/account/pro");
    await expect(signedIn.locator("#plan-monthly")).toContainText(monthly);
    await expect(signedIn.locator("#plan-yearly")).toContainText(yearly);
  } finally {
    await context.close();
  }
});
