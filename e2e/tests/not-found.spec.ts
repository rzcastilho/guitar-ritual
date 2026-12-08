import { test, expect } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { expectLayoutSound } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// US5: an unknown address shows the catalog's not-found screen with a way back.
test("unknown address answers 404 with text and a link back", async ({ page }) => {
  const response = await page.goto("/this-path-does-not-exist");
  expect(response?.status()).toBe(404);
  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");
  await expect(page.locator("main h1")).toHaveText("Página não encontrada");
  await expect(page.locator("main p").first()).toBeVisible();

  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
  await expectLayoutSound(page);
  await expectTargetsLargeEnough(page);

  await page.locator("#back-link").click();
  await expect(page).toHaveURL(/\/$/);
});

test("the 404 page follows the emulated color scheme in both directions", async ({ page }) => {
  const color = () => page.evaluate(() => getComputedStyle(document.body).backgroundColor);
  await page.emulateMedia({ colorScheme: "light" });
  await page.goto("/this-path-does-not-exist");
  expect(await color()).toBe("rgb(244, 244, 248)");
  await page.emulateMedia({ colorScheme: "dark" });
  await expect.poll(color).toBe("rgb(20, 21, 28)");
  await page.emulateMedia({ colorScheme: "light" });
  await expect.poll(color).toBe("rgb(244, 244, 248)");
});
