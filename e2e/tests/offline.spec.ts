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

test("a live indicator appears when the connection drops and goes away on restore", async ({ page, context }) => {
  await page.goto("/terms");
  const indicator = page.locator("#offline-indicator");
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
  await expect(indicator).toBeEmpty();
});

test("the offline page follows the emulated color scheme in both directions", async ({ page }) => {
  const color = () => page.evaluate(() => getComputedStyle(document.body.parentElement!).backgroundColor);
  await page.emulateMedia({ colorScheme: "light" });
  await page.goto("/offline");
  expect(await color()).toBe("rgb(244, 244, 248)");
  await page.emulateMedia({ colorScheme: "dark" });
  await expect.poll(color).toBe("rgb(20, 21, 28)");
  await page.emulateMedia({ colorScheme: "light" });
  await expect.poll(color).toBe("rgb(244, 244, 248)");
});
