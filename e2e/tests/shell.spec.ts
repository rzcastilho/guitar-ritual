import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";

// 010 US2: rebuilt app shell, navigation and account menu (contracts/ui-shell.md).
const trigger = "#account-menu-trigger";
const panel = "#account-menu-panel";
const SIGNED_IN = [
  { path: "/plan", current: "nav-plan" },
  { path: "/practice", current: "nav-practice" },
  { path: "/exercises", current: "nav-exercises" },
  { path: "/exercises/new", current: "nav-exercises" },
];

test("lockup leads to /plan and exactly one item is current on every page", async ({ page }) => {
  await signIn(page, { sub: "e2e-shell-nav" });
  for (const { path, current } of SIGNED_IN) {
    await page.goto(path);
    const lockup = page.locator("#brand-lockup");
    await expect(lockup).toHaveAttribute("href", "/plan");
    await expect(lockup.locator("svg")).toHaveAttribute("aria-hidden", "true");
    await expect(page.locator("#main-nav [aria-current='page']")).toHaveCount(1);
    await expect(page.locator(`#${current}`)).toHaveAttribute("aria-current", "page");
  }
  await page.goto("/exercises");
  await page.locator("#brand-lockup").click();
  await expect(page).toHaveURL(/\/plan$/);
});

test("account menu: open focuses the first panel control, re-activation and Escape return to the pill", async ({ page }) => {
  await signIn(page, { sub: "e2e-shell-menu" });

  await page.locator(trigger).click();
  await expect(page.locator(trigger)).toHaveAttribute("aria-expanded", "true");
  await expect(page.locator(panel)).toBeVisible();
  await expect(page.locator("#language-option-pt-BR")).toBeFocused();

  await page.locator(trigger).click();
  await expect(page.locator(panel)).toBeHidden();
  await expect(page.locator(trigger)).toHaveAttribute("aria-expanded", "false");
  await expect(page.locator(trigger)).toBeFocused();

  await page.locator(trigger).click();
  await page.keyboard.press("Escape");
  await expect(page.locator(panel)).toBeHidden();
  await expect(page.locator(trigger)).toHaveAttribute("aria-expanded", "false");
  await expect(page.locator(trigger)).toBeFocused();

  await page.locator(trigger).click();
  await page.locator("main h1").click();
  await expect(page.locator(panel)).toBeHidden();
  await expect(page.locator(trigger)).toHaveAttribute("aria-expanded", "false");
});

test("account menu without a photo shows the person placeholder", async ({ page }) => {
  // A name gives initials; the person icon is for an account with no name and no photo.
  await signIn(page, { sub: "e2e-shell-nophoto", picture: "", omit: ["picture", "name"] });
  await expect(page.locator("#account-menu-placeholder")).toBeVisible();
  await expect(page.locator("#account-menu-placeholder svg, #account-menu-placeholder .hero-user")).toHaveCount(1);
  await expect(page.locator("#account-menu-avatar")).toHaveCount(0);
});

test("the panel fits the viewport at 320 wide and the page does not scroll sideways", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  await signIn(page, { sub: "e2e-shell-320" });
  await page.locator(trigger).click();
  const box = await page.locator(panel).boundingBox();
  expect(box).not.toBeNull();
  expect(box!.width).toBeLessThanOrEqual(288);
  expect(box!.x).toBeGreaterThanOrEqual(0);
  expect(box!.x + box!.width).toBeLessThanOrEqual(320);
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(overflow).toBeLessThanOrEqual(0);
});

test("tab icon links are present and resolve", async ({ page, request }) => {
  await signIn(page, { sub: "e2e-shell-icon" });
  const svg = page.locator("link[rel='icon'][type='image/svg+xml']");
  const ico = page.locator("link[rel='icon'][sizes='32x32']");
  await expect(svg).toHaveCount(1);
  await expect(ico).toHaveCount(1);
  for (const link of [svg, ico]) {
    const href = await link.getAttribute("href");
    expect((await request.get(href!)).status()).toBe(200);
  }
});

test("sign-in lockup links home with an accessible name; no navigation or account menu", async ({ page }) => {
  await page.goto("/sign-in");
  await expect(page.locator("a#brand-lockup")).toBeVisible();
  await expect(page.locator("a#brand-lockup")).toHaveAttribute("href", "/");
  await expect(page.locator("a#brand-lockup")).toHaveAttribute("aria-label", /.+/);
  await expect(page.locator("#main-nav")).toHaveCount(0);
  await expect(page.locator("#account-menu")).toHaveCount(0);
});

test("terms, privacy and offline keep the plain-text lockup", async ({ page }) => {
  for (const path of ["/terms", "/privacy", "/offline"]) {
    await page.goto(path);
    await expect(page.locator("span#brand-lockup")).toBeVisible();
    await expect(page.locator("a#brand-lockup")).toHaveCount(0);
    expect(await page.locator("#brand-lockup").evaluate((el) => el.tabIndex)).toBe(-1);
  }
});
