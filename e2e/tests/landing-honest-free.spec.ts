import { test, expect } from "@playwright/test";
import { closeShop } from "../support/billing";

// 056 US1-US3: the landing's free fact and price FAQ no longer say "no paid tier", and the terms disclose optional paid features (contracts/public-copy.md §§ 1-3).

const languages = [
  { name: "English", locale: "en-US", path: "/", value: "$0", label: "Free to start", startFree: "Start free",
    termsPath: "/terms",
    paidFeatures: "Fretmonk may offer optional paid features. Nobody is charged without choosing to buy, and we tell you before a feature you already use becomes paid.",
    answer: "Yes. Planning, practicing with the timer, metronome and tuner, logging tempos and copying plans are free. Optional paid features may come later." },
  { name: "Portuguese", locale: "pt-BR", path: "/pt-BR", value: "R$ 0", label: "Gratuito para começar", startFree: "Começar grátis",
    termsPath: "/pt-BR/terms",
    paidFeatures: "O Fretmonk pode oferecer recursos pagos opcionais. Ninguém é cobrado sem escolher comprar, e avisamos antes que um recurso que você já usa passe a ser pago.",
    answer: "Sim. Planejar, praticar com cronômetro, metrônomo e afinador, registrar andamentos e copiar planos é gratuito. Recursos pagos opcionais podem vir depois." },
] as const;

for (const language of languages) {
  test.describe(language.name, () => {
    test.use({ locale: language.locale });

    // 072: with the shop open the landing carries the open wording (`billing-trial-landing`); these
    // tests are about the closed one.
    test.beforeEach(async ({ page }) => {
      await closeShop(page);
    });

    test(`the free fact reads "${language.label}" and Start free stays`, async ({ page }) => {
      await page.emulateMedia({ reducedMotion: "reduce" });
      await page.setViewportSize({ width: 1440, height: 900 });
      await page.goto(language.path);

      const fact = page.locator("#landing-facts .landing-fact").first();
      await expect(fact.locator(".landing-fact-value")).toHaveText(language.value);
      await expect(fact.locator(".landing-fact-label")).toHaveText(language.label);
      await expect(page.locator("#landing-facts")).not.toContainText(/no paid tier|sem plano pago/i);

      await expect(page.locator("#landing-status-tag")).toBeVisible();

      // The top bar's Start free button shows once the hero has scrolled away.
      await page.locator("#features").scrollIntoViewIfNeeded();
      await expect(page.locator("#landing-start-free")).toBeVisible();
      await expect(page.locator("#landing-start-free")).toHaveText(language.startFree);
    });

    test("the price question answers honestly", async ({ page }) => {
      await page.emulateMedia({ reducedMotion: "reduce" });
      await page.setViewportSize({ width: 1440, height: 900 });
      await page.goto(language.path);

      const question = page.locator("#landing-q-free");
      await question.locator("summary").click();
      await expect(question).toHaveAttribute("open", "");
      await expect(question.locator("p")).toBeVisible();
      await expect(question.locator("p")).toHaveText(language.answer);
    });

    test("the terms disclose optional paid features", async ({ page }) => {
      await page.emulateMedia({ reducedMotion: "reduce" });
      await page.setViewportSize({ width: 1440, height: 900 });
      await page.goto(language.termsPath);

      await expect(page.locator("#terms-paid-features")).toBeVisible();
      await expect(page.locator("#terms-paid-features")).toHaveText(language.paidFeatures);
      await expect(page.locator("#provisional-notice")).toBeVisible();
    });
  });
}
