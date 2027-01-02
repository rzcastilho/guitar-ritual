import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";

const focusRing = (page: import("@playwright/test").Page) =>
  page.evaluate(() => {
    const s = getComputedStyle(document.activeElement as Element);
    return { width: parseFloat(s.outlineWidth), style: s.outlineStyle };
  });

test("sign-in: Tab reaches the Google button, the email form, terms, then privacy with a visible focus ring", async ({ page }) => {
  await page.goto("/sign-in");
  await page.keyboard.press("Tab");
  await expect(page.locator(".skip-link")).toBeFocused();

  await page.keyboard.press("Tab");
  await expect(page.locator("#brand-lockup")).toBeFocused();

  await page.keyboard.press("Tab");
  await expect(page.locator("#google-sign-in")).toBeFocused();
  expect((await focusRing(page)).width).toBeGreaterThanOrEqual(2);

  for (const id of ["email-sign-in-address", "email-sign-in-submit"]) {
    await page.keyboard.press("Tab");
    await expect(page.locator(`#${id}`)).toBeFocused();
    expect((await focusRing(page)).width).toBeGreaterThanOrEqual(2);
  }

  await page.keyboard.press("Tab");
  await expect(page.locator("main a[href='/terms']")).toBeFocused();
  const ring = await focusRing(page);
  expect(ring.style).not.toBe("none");
  expect(ring.width).toBeGreaterThanOrEqual(2);

  await page.keyboard.press("Tab");
  await expect(page.locator("main a[href='/privacy']")).toBeFocused();
  expect((await focusRing(page)).width).toBeGreaterThanOrEqual(2);

  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(/\/privacy$/);
});

test("frame: skip link, lockup, Plan, Practice, Exercises, Gallery, Progress, account pill, each with a focus ring", async ({ page }) => {
  await signIn(page);
  await page.goto("/plan");
  await page.keyboard.press("Tab");
  await expect(page.locator(".skip-link")).toBeFocused();
  const box = await page.locator(".skip-link").boundingBox();
  expect(box?.height).toBeGreaterThanOrEqual(44);

  await page.keyboard.press("Tab");
  await expect(page.locator("#brand-lockup")).toBeFocused();
  expect((await focusRing(page)).width).toBeGreaterThanOrEqual(2);

  for (const id of ["plan", "practice", "exercises", "gallery", "progress"]) {
    await page.keyboard.press("Tab");
    const item = page.locator(`nav a[href='/${id}']`);
    await expect(item).toBeFocused();
    expect((await item.innerText()).trim().length).toBeGreaterThan(0);
    expect((await focusRing(page)).width).toBeGreaterThanOrEqual(2);
  }

  await page.keyboard.press("Tab");
  const pill = page.locator("#account-menu-trigger");
  await expect(pill).toBeFocused();
  await expect(pill).toHaveAttribute("aria-expanded", "false");
  expect((await focusRing(page)).width).toBeGreaterThanOrEqual(2);
  await page.keyboard.press("Enter");
  await expect(pill).toHaveAttribute("aria-expanded", "true");
});

test("Enter activates the focused menu item", async ({ page }) => {
  await signIn(page);
  await page.goto("/plan");
  await page.locator("nav a[href='/exercises']").focus();
  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(/\/exercises$/);
  await expect(page.locator("nav a[href='/exercises']")).toHaveAttribute("aria-current", "page");
});

test("skip link moves focus to the main content", async ({ page }) => {
  await signIn(page);
  await page.goto("/plan");
  await page.keyboard.press("Tab");
  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(/#main$/);
});

test("011 US2: Enter and Space select a theme option and Escape closes the panel", async ({ page }) => {
  await signIn(page);
  await page.goto("/plan");
  await page.locator("#account-menu-trigger").click();

  await page.locator("#theme-option-dark").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#theme-option-dark")).toHaveAttribute("aria-pressed", "true");

  await page.locator("#theme-option-light").focus();
  await page.keyboard.press("Space");
  await expect(page.locator("#theme-option-light")).toHaveAttribute("aria-pressed", "true");

  await page.keyboard.press("Escape");
  await expect(page.locator("#account-menu-panel")).toBeHidden();
  await expect(page.locator("#account-menu-trigger")).toBeFocused();
});
