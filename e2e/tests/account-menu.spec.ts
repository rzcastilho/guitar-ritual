import { test, expect } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signIn } from "../support/auth";

// US3: account menu and sign-out.

const trigger = "#account-menu-trigger";
const panel = "#account-menu-panel";

test("US3-1: the menu shows who is signed in", async ({ page }) => {
  await signIn(page, { sub: "e2e-menu", name: "Menu Person", email: "menu.person@example.test" });

  await expect(page.locator(trigger)).toHaveAttribute("aria-expanded", "false");
  await expect(page.locator(panel)).toBeHidden();

  await page.locator(trigger).click();
  await expect(page.locator(trigger)).toHaveAttribute("aria-expanded", "true");
  await expect(page.locator("#account-name")).toHaveText("Menu Person");
  await expect(page.locator("#account-email")).toHaveText("menu.person@example.test");
  await expect(page.locator("#account-provider")).toBeVisible();
  await expect(page.locator("#sign-out")).toBeVisible();
  await expect(page.locator("form[action='/sign-out'] button#sign-out")).toHaveAttribute("type", "submit");
});

test("US3-2: the menu closes by trigger, outside click and Escape", async ({ page }) => {
  await signIn(page, { sub: "e2e-menu-close" });

  await page.locator(trigger).click();
  await expect(page.locator(panel)).toBeVisible();
  await page.locator(trigger).click();
  await expect(page.locator(panel)).toBeHidden();

  await page.locator(trigger).click();
  await page.locator("main h1").click();
  await expect(page.locator(panel)).toBeHidden();

  await page.locator(trigger).click();
  await page.keyboard.press("Escape");
  await expect(page.locator(panel)).toBeHidden();
  await expect(page.locator(trigger)).toBeFocused();
});

test("US3-3: signing out returns to sign-in and internal addresses are restricted", async ({ page }) => {
  await signIn(page, { sub: "e2e-sign-out" });

  await page.locator(trigger).click();
  await page.locator("#sign-out").click();
  await expect(page).toHaveURL(/\/sign-in$/);
  await expect(page.locator("#google-sign-in")).toBeVisible();
  await expect(page.locator("#notice-restricted")).toHaveCount(0);

  await page.goto("/plan");
  await expect(page.locator("#notice-restricted")).toBeVisible();
});

test("US3-4: the back button shows the sign-in screen only", async ({ page }) => {
  await signIn(page, { sub: "e2e-back" });
  await page.locator(trigger).click();
  await page.locator("#sign-out").click();
  await expect(page.locator("#google-sign-in")).toBeVisible();

  await page.goBack();
  await expect(page.locator("#google-sign-in")).toBeVisible();
  await expect(page.locator(trigger)).toHaveCount(0);
});

test("US3-5: another tab is sent to sign-in on its next interaction", async ({ context, page }) => {
  await signIn(page, { sub: "e2e-two-tabs" });
  const other = await context.newPage();
  await other.goto("/plan");
  await expect(other.locator(trigger)).toBeVisible();

  await page.locator(trigger).click();
  await page.locator("#sign-out").click();
  await expect(page.locator("#google-sign-in")).toBeVisible();

  await other.locator("#account-menu-trigger").click().catch(() => {});
  await other.goto("/practice");
  await expect(other.locator("#google-sign-in")).toBeVisible();
});

test("US3-6: signing out in one browser leaves another one signed in", async ({ browser }) => {
  const first = await browser.newContext();
  const second = await browser.newContext();
  const a = await first.newPage();
  const b = await second.newPage();

  await signIn(a, { sub: "e2e-contexts" });
  await signIn(b, { sub: "e2e-contexts" });

  await a.locator(trigger).click();
  await a.locator("#sign-out").click();
  await expect(a.locator("#google-sign-in")).toBeVisible();

  await b.goto("/exercises");
  await expect(b.locator(trigger)).toBeVisible();

  await first.close();
  await second.close();
});

test("US3: axe finds no violations with the menu open", async ({ page }) => {
  await signIn(page, { sub: "e2e-menu-axe" });
  await page.locator(trigger).click();
  await expect(page.locator(panel)).toBeVisible();

  const results = await new AxeBuilder({ page }).analyze();
  expect(results.violations).toEqual([]);
});

test("011 US2 / 026: Tab order in the open panel is the language items, the theme items, the session-end animation items, Reminders, Sign-in methods, Install app, Export my data, Delete account, then Sign out", async ({ page }) => {
  await signIn(page, { sub: "e2e-theme-tab" });
  await page.locator(trigger).click();
  // Opening the panel focuses its first control, the first language item.
  const order = [
    "language-option-pt-BR",
    "language-option-en-US",
    "theme-option-system",
    "theme-option-dark",
    "theme-option-light",
    "session-end-animation-on",
    "session-end-animation-off",
    "account-reminders-link",
    "account-sign-in-methods-link",
    "account-install-button",
    "account-export-link",
    "account-delete-link",
    "sign-out",
  ];
  for (const [index, id] of order.entries()) {
    await expect(page.locator(`#${id}`)).toBeFocused();
    if (index < order.length - 1) await page.keyboard.press("Tab");
  }
});

test("011 US2: the panel with the theme control has no axe violations in both themes", async ({ page }) => {
  await signIn(page, { sub: "e2e-theme-axe" });
  await page.locator(trigger).click();
  for (const theme of ["dark", "light"]) {
    await page.locator(`#theme-option-${theme}`).click();
    await expect(page.locator("html")).toHaveAttribute("data-theme", theme);
    const results = await new AxeBuilder({ page }).analyze();
    expect(results.violations).toEqual([]);
  }
});

test("036: the account menu lists Export my data, Delete account, then Sign out, in that order", async ({ page }) => {
  await signIn(page, { sub: "e2e-menu-order" });
  await page.locator(trigger).click();

  const y = async (id: string) => (await page.locator(`#${id}`).boundingBox())!.y;
  const exportY = await y("account-export-link");
  const deleteY = await y("account-delete-link");
  const signOutY = await y("sign-out");
  expect(exportY).toBeLessThan(deleteY);
  expect(deleteY).toBeLessThan(signOutY);
  await expect(page.locator("#account-delete-link")).toHaveAttribute("href", "/account/delete");
});
