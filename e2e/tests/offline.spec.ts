import { test, expect, type Page } from "@playwright/test";

// US4: clear message when offline (SC-008, FR-011, FR-018).
//
// Service workers need a secure context. If Chromium refuses the self-signed
// certificate of https://localhost:4443 for registration, run the suite against
// the HTTP-localhost fallback from plan.md (http://localhost is a secure context).

async function visitOnce(page: Page) {
  await page.goto("/");
  await page.evaluate(() => navigator.serviceWorker.ready);
  // The notice is cached on install; a reload lets the active worker take control of the page.
  await page.reload();
  await page.waitForFunction(() => navigator.serviceWorker.controller !== null);
}

test("opening any address offline shows the offline notice", async ({ page, context }) => {
  await visitOnce(page);
  await context.setOffline(true);

  for (const path of ["/", "/plan", "/terms"]) {
    await page.goto(path).catch(() => {});
    await expect(page.locator("main h1")).toBeVisible();
    await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");
    await expect(page.locator("a#try-again")).toBeVisible();
    await expect(page.locator("a#try-again")).toHaveAttribute("href", "");
  }

  await context.setOffline(false);
});

test("a live banner appears when the connection drops and goes away on restore", async ({ page, context }) => {
  await page.goto("/terms");
  const indicator = page.locator("#offline-banner");
  await expect(indicator).toBeHidden();
  const before = await page.locator("main").innerHTML();

  await context.setOffline(true);
  await expect(indicator).toBeVisible();
  await expect(indicator).toHaveAttribute("role", "status");
  await expect(indicator).not.toBeEmpty();
  await expect(page.locator("main h1")).toBeVisible();
  expect(await page.locator("main").innerHTML()).toBe(before);

  await context.setOffline(false);
  await expect(indicator).toBeHidden();
});

test("the offline page follows the emulated color scheme in both directions", async ({ page }) => {
  const color = () => page.evaluate(() => getComputedStyle(document.body).backgroundColor);
  await page.emulateMedia({ colorScheme: "light" });
  await page.goto("/offline");
  expect(await color()).toBe("rgb(244, 244, 248)");
  await page.emulateMedia({ colorScheme: "dark" });
  await expect.poll(color).toBe("rgb(20, 21, 28)");
  await page.emulateMedia({ colorScheme: "light" });
  await expect.poll(color).toBe("rgb(244, 244, 248)");
});

test("the offline page has a brand-only top bar and the shared type", async ({ page }) => {
  await page.goto("/offline");
  await expect(page.locator("#top-bar #brand-lockup")).toBeVisible();
  await expect(page.locator("#top-bar a, #top-bar button")).toHaveCount(0);
  await expect(page.locator("style")).toHaveCount(1);
  const target = await page.locator("a#try-again").boundingBox();
  expect(target!.height).toBeGreaterThanOrEqual(44);
});
