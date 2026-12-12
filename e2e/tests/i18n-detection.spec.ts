import { test, expect, type Browser } from "@playwright/test";
import { signIn } from "../support/auth";

// US1: the interface language follows the browser (signed out) or the account (signed in).

const lang = (page: import("@playwright/test").Page) => page.locator("html");

async function visit(browser: Browser, locale: string | undefined, headers?: Record<string, string>) {
  const context = await browser.newContext({
    ignoreHTTPSErrors: true,
    ...(locale ? { locale } : {}),
    extraHTTPHeaders: headers ?? {},
  });
  const page = await context.newPage();
  await page.goto("/sign-in");
  return { page, context };
}

for (const [header, expected] of [
  ["pt-BR", "pt-BR"],
  ["en-US", "en-US"],
  ["es-ES", "en-US"],
] as const) {
  test(`US1-1: a ${header} browser sees ${expected}`, async ({ browser }) => {
    const { page, context } = await visit(browser, header, { "accept-language": header });
    await expect(lang(page)).toHaveAttribute("lang", expected);
    await context.close();
  });
}

test("US1-2: a browser with no language header sees English", async ({ browser }) => {
  const context = await browser.newContext({ ignoreHTTPSErrors: true });
  await context.route("**/*", (route) => {
    const headers = { ...route.request().headers() };
    delete headers["accept-language"];
    return route.continue({ headers });
  });
  const page = await context.newPage();
  await page.goto("/sign-in");
  await expect(lang(page)).toHaveAttribute("lang", "en-US");
  await context.close();
});

test("US1-3: the account language overrides the browser language and follows the account", async ({ browser }) => {
  const persona = { sub: `e2e-i18n-${Date.now()}`, name: "Lang Person", email: "lang.person@example.test" };

  const english = await browser.newContext({ ignoreHTTPSErrors: true, locale: "en-US", extraHTTPHeaders: { "accept-language": "en-US" } });
  const first = await english.newPage();
  await signIn(first, persona);
  await expect(lang(first)).toHaveAttribute("lang", "en-US");

  // Second context: a Portuguese browser signing the same account in still gets English.
  const portuguese = await browser.newContext({ ignoreHTTPSErrors: true, locale: "pt-BR", extraHTTPHeaders: { "accept-language": "pt-BR" } });
  const second = await portuguese.newPage();
  await signIn(second, persona);
  await expect(lang(second)).toHaveAttribute("lang", "en-US");

  await english.close();
  await portuguese.close();
});
