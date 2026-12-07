import { test, expect } from "@playwright/test";

// US1: open the product, read what it is, open terms and privacy.
for (const width of [320, 768, 1920]) {
  test(`sign-in shows the introduction at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await page.goto("/");
    await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");
    await expect(page.locator("main h1")).toBeVisible();
    await expect(page.locator("#introduction")).toBeVisible();
    await expect(page.locator("main a[href='/terms']")).toBeVisible();
    await expect(page.locator("main a[href='/privacy']")).toBeVisible();
    await expect(page.locator("main button, main form")).toHaveCount(0);
    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
    );
    expect(overflow).toBeLessThanOrEqual(0);
  });
}

test("terms and privacy open and link back (SC-001, under 30 seconds)", async ({ page }) => {
  const started = Date.now();
  await page.goto("/");
  await page.locator("main a[href='/terms']").click();
  await expect(page).toHaveURL(/\/terms$/);
  await expect(page.locator("main h1")).toBeVisible();
  await expect(page.locator(".provisional-notice")).toBeVisible();
  await page.locator("main a[href='/']").click();
  await page.locator("main a[href='/privacy']").click();
  await expect(page).toHaveURL(/\/privacy$/);
  await expect(page.locator(".provisional-notice")).toBeVisible();
  expect(Date.now() - started).toBeLessThan(30_000);
});
