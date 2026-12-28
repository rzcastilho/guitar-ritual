import { test, expect, type Page } from "@playwright/test";
import { expectLayoutSound } from "../support/layout";

// 055: the landing, terms and privacy pages have stable Portuguese addresses, a search-engine
// head, crawler files and a language link in the footer (contracts/public-routes.md, head-tags.md,
// crawler-files.md).

// The project default is pt-BR; the English addresses are visited with an English browser.
test.use({ locale: "en-US" });

const origin = (page: Page) => new URL(page.url()).origin;
const attr = (page: Page, selector: string, name: string) => page.locator(selector).getAttribute(name);

test("/pt-BR answers in Portuguese with no language preference", async ({ browser }) => {
  const context = await browser.newContext({ locale: "en-US", extraHTTPHeaders: { "accept-language": "en" }, ignoreHTTPSErrors: true });
  const page = await context.newPage();
  await page.goto("/pt-BR");

  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");
  await expect(page.locator("#landing-language-pt-br")).toHaveAttribute("aria-current", "page");
  await expect(page.locator("h1")).toHaveCount(1);
  await context.close();
});

test("the head of / and /pt-BR carries one canonical, three alternates and the preview tags", async ({ page }) => {
  for (const [path, english, portuguese, locale] of [
    ["/", "/", "/pt-BR", "en_US"],
    ["/pt-BR", "/", "/pt-BR", "pt_BR"],
  ]) {
    await page.goto(path);
    const base = origin(page);

    await expect(page.locator("link[rel=canonical]")).toHaveCount(1);
    expect(await attr(page, "link[rel=canonical]", "href")).toBe(`${base}${path}`);
    await expect(page.locator("link[rel=alternate][hreflang]")).toHaveCount(3);
    expect(await attr(page, "link[hreflang=en]", "href")).toBe(`${base}${english}`);
    expect(await attr(page, "link[hreflang=pt-BR]", "href")).toBe(`${base}${portuguese}`);
    expect(await attr(page, "link[hreflang=x-default]", "href")).toBe(`${base}${english}`);

    await expect(page.locator("meta[name=description]")).toHaveCount(1);
    expect(await attr(page, "meta[property='og:url']", "content")).toBe(`${base}${path}`);
    expect(await attr(page, "meta[property='og:image']", "content")).toBe(`${base}/images/og-image.png`);
    expect(await attr(page, "meta[property='og:locale']", "content")).toBe(locale);
    expect(await attr(page, "meta[name='twitter:card']", "content")).toBe("summary_large_image");
  }
});

test("the footer language links reach each version and mark the current one", async ({ page }) => {
  await page.goto("/");
  await expect(page.locator("#landing-language-en")).toHaveAttribute("aria-current", "page");
  await expect(page.locator("#landing-language-pt-br")).not.toHaveAttribute("aria-current", /.*/);

  await page.locator("#landing-language-pt-br").click();
  await expect(page).toHaveURL(/\/pt-BR$/);
  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");
  await expect(page.locator("#landing-language-pt-br")).toHaveAttribute("aria-current", "page");

  await page.locator("#landing-language-en").click();
  await expect(page).toHaveURL(/\/$/);
  await expect(page.locator("html")).toHaveAttribute("lang", "en-US");
});

test("the footer language links take keyboard focus", async ({ page }) => {
  await page.goto("/");
  const link = page.locator("#landing-language-pt-br");
  await link.focus();
  await expect(link).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(/\/pt-BR$/);
});

for (const width of [320, 1440]) {
  test(`the footer language links are 44 points tall and the page does not overflow at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    for (const path of ["/", "/pt-BR"]) {
      await page.goto(path);
      for (const id of ["#landing-language-en", "#landing-language-pt-br"]) {
        const link = page.locator(id);
        await link.scrollIntoViewIfNeeded();
        const box = await link.boundingBox();
        expect(box!.height).toBeGreaterThanOrEqual(44);
        expect(box!.width).toBeGreaterThanOrEqual(44);
      }
      await expectLayoutSound(page);
    }
  });
}

test("/robots.txt and /sitemap.xml use the origin of the host", async ({ request, page }) => {
  await page.goto("/");
  const base = origin(page);

  const robots = await request.get("/robots.txt");
  expect(robots.status()).toBe(200);
  expect(robots.headers()["content-type"]).toContain("text/plain");
  const robotsBody = await robots.text();
  expect(robotsBody).toContain(`Sitemap: ${base}/sitemap.xml`);
  expect(robotsBody).not.toMatch(/disallow/i);

  const sitemap = await request.get("/sitemap.xml");
  expect(sitemap.status()).toBe(200);
  expect(sitemap.headers()["content-type"]).toContain("application/xml");
  const locs = Array.from((await sitemap.text()).matchAll(/<loc>([^<]+)<\/loc>/g), (m) => m[1]);
  // 061: seven fixed entries, then one per findable team plan and public publication, whose number
  // depends on what the shared database holds when this spec runs.
  const fixed = ["/", "/terms", "/privacy", "/pt-BR", "/pt-BR/terms", "/pt-BR/privacy", "/gallery"].map((p) => `${base}${p}`);
  expect(locs.slice(0, fixed.length)).toEqual(fixed);
  for (const loc of locs.slice(fixed.length)) {
    expect(loc).toMatch(new RegExp(`^${base}(/pt-BR)?/gallery/(plans|publications)/[^/?#]+$`));
  }
  expect(new Set(locs).size).toBe(locs.length);
});

test("X-Robots-Tag is noindex on /sign-in and absent on the public pages", async ({ request }) => {
  const signIn = await request.get("/sign-in?return_to=/plan");
  expect(signIn.status()).toBe(200);
  expect(signIn.headers()["x-robots-tag"]).toBe("noindex");

  for (const path of ["/", "/terms", "/privacy", "/pt-BR", "/pt-BR/terms", "/pt-BR/privacy"]) {
    const response = await request.get(path);
    expect(response.headers()["x-robots-tag"], path).toBeUndefined();
  }
});
