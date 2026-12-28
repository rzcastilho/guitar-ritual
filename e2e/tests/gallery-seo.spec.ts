import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// 061 US1: the Portuguese-prefix address of a team plan shows Portuguese whatever the reader's
// account or browser says, and never writes the language. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

const KEY = "pentatonic-starter";

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function expectConnected(page: import("@playwright/test").Page) {
  await expect(page.locator(".phx-connected").first()).toBeVisible();
}

test("a visitor with an English browser reads the /pt-BR address in Portuguese", async ({ page }) => {
  await page.goto(`/pt-BR/gallery/plans/${KEY}`);
  await expectConnected(page);

  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await expect(page.locator("link[rel=canonical]")).toHaveAttribute("href", new RegExp(`/pt-BR/gallery/plans/${KEY}$`));

  // The existing address is unchanged for the same browser.
  await page.goto(`/gallery/plans/${KEY}`);
  await expect(page.locator("html")).toHaveAttribute("lang", "en-US");
});

test("exercise and sign-in links of the /pt-BR page stay under /pt-BR", async ({ page }) => {
  await page.goto(`/pt-BR/gallery/plans/${KEY}`);
  await expectConnected(page);

  const exercise = page.locator("#gallery-week a[href*='/exercises/']").first();
  await expect(exercise).toHaveAttribute("href", new RegExp(`^/pt-BR/gallery/plans/${KEY}/exercises/`));

  const signInHref = await page.locator("#visitor-sign-in").getAttribute("href");
  expect(new URL(signInHref!, "http://x").searchParams.get("return_to")).toBe(`/pt-BR/gallery/plans/${KEY}`);

  await exercise.click();
  await expect(page).toHaveURL(new RegExp(`/pt-BR/gallery/plans/${KEY}/exercises/[^/?]+$`));
  await expect(page.locator("#gallery-exercise-name")).toBeVisible();
  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");

  await page.locator("#gallery-exercise-back").click();
  await expect(page).toHaveURL(new RegExp(`/pt-BR/gallery/plans/${KEY}$`));
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
});

test("a signed-in English account reads /pt-BR in Portuguese and keeps its language", async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await signIn(page, { sub: `seo-${id}`, email: `seo-${id}@example.com`, name: "Ana Souza" });

  await page.goto(`/pt-BR/gallery/plans/${KEY}`);
  await expectConnected(page);
  await expect(page).toHaveURL(new RegExp(`/pt-BR/gallery/plans/${KEY}$`));
  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");

  await page.goto(`/gallery/plans/${KEY}`);
  await expect(page.locator("html")).toHaveAttribute("lang", "en-US");
});

test("/pt-BR/gallery/publications/:id has no route, and the existing plan address still opens", async ({ page }) => {
  const prefixed = await page.goto("/pt-BR/gallery/publications/00000000-0000-4000-8000-000000000000");
  expect(prefixed?.status()).toBe(404);

  await page.goto(`/gallery/plans/${KEY}`);
  await expectConnected(page);
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await expect(page).toHaveURL(new RegExp(`/gallery/plans/${KEY}$`));
});
