import { test, expect, type Page } from "@playwright/test";
import { signIn, fillConsent, dismissWelcome } from "../support/auth";

// 064 US1: installable app: manifest, icons, head tags, window color, signed-out launch.

const themeTags = (page: Page) =>
  page.locator('meta[name="theme-color"]').evaluateAll((nodes) =>
    nodes.map((node) => ({ content: node.getAttribute("content"), media: node.getAttribute("media") })),
  );

test("the manifest declares the installed app and its icons are reachable", async ({ request }) => {
  const response = await request.get("/manifest.webmanifest");
  expect(response.status()).toBe(200);
  expect(response.headers()["content-type"]).toContain("application/manifest+json");
  expect(response.headers()["cache-control"]).toBe("no-cache");

  const manifest = await response.json();
  expect(manifest).toMatchObject({
    id: "/",
    name: "Fretmonk",
    short_name: "Fretmonk",
    start_url: "/practice",
    scope: "/",
    display: "standalone",
  });
  expect(manifest.orientation).toBeUndefined();
  expect(manifest.background_color).toMatch(/^#[0-9a-f]{6}$/i);
  expect(manifest.theme_color).toBe(manifest.background_color);
  expect(manifest.icons.map((icon: { sizes: string; purpose: string }) => `${icon.sizes}/${icon.purpose}`)).toEqual([
    "192x192/any",
    "512x512/any",
    "512x512/maskable",
  ]);

  for (const src of [...manifest.icons.map((icon: { src: string }) => icon.src), "/images/app/apple-touch-icon-180.png"]) {
    const icon = await request.get(src);
    expect(icon.status(), src).toBe(200);
    expect(icon.headers()["content-type"], src).toContain("image/png");
  }
});

for (const path of ["/", "/sign-in"]) {
  test(`${path} carries the install head tags and both window colors`, async ({ page }) => {
    await page.goto(path);

    await expect(page.locator('link[rel="manifest"]')).toHaveAttribute("href", "/manifest.webmanifest");
    await expect(page.locator('link[rel="apple-touch-icon"]')).toHaveAttribute("href", /apple-touch-icon-180(-[0-9a-f]+)?\.png/);
    await expect(page.locator('meta[name="apple-mobile-web-app-title"]')).toHaveAttribute("content", "Fretmonk");

    const tags = await themeTags(page);
    expect(tags.map((tag) => tag.media)).toEqual(["(prefers-color-scheme: dark)", "(prefers-color-scheme: light)"]);
  });
}

test("switching the theme in the account menu rewrites the theme-color tags", async ({ page }) => {
  await signIn(page, { sub: "e2e-app-window-color" });
  const system = await themeTags(page);
  expect(system).toHaveLength(2);
  const [dark, light] = system.map((tag) => tag.content);
  expect(dark).not.toBe(light);

  await page.locator("#account-menu-trigger").click();
  await page.locator("#theme-option-light").click();
  await expect.poll(() => themeTags(page)).toEqual([{ content: light, media: null }]);

  await page.locator("#theme-option-dark").click();
  await expect.poll(() => themeTags(page)).toEqual([{ content: dark, media: null }]);

  await page.locator("#theme-option-system").click();
  await expect.poll(() => themeTags(page)).toEqual(system);
});

test("a signed-out launch of /practice ends on /practice after sign-in; plain sign-in lands on /plan", async ({ page }) => {
  await page.goto("/practice");
  await expect(page).toHaveURL(/\/sign-in\?return_to=%2Fpractice$/);

  const [popup] = await Promise.all([page.waitForEvent("popup"), page.locator("#google-sign-in").click()]);
  await expect(popup.locator("#simulated-google-form")).toBeVisible();
  await fillConsent(popup, { sub: "e2e-app-launch" });
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(/\/practice$/);
  await dismissWelcome(page);

  await page.context().clearCookies();
  await signIn(page, { sub: "e2e-app-plain" });
  await expect(page).toHaveURL(/\/plan$/);
});
