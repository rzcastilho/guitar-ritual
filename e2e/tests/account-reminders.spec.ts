import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";

// 063 practice reminders: the Reminders screen behind the account menu (US1).

test.use({ locale: "en-US", timezoneId: "America/Sao_Paulo" });

function persona() {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `reminders-${id}`, email: `reminders-${id}@example.com`, name: "Reminders Tester" };
}

async function openFromMenu(page: import("@playwright/test").Page) {
  await page.locator("#account-menu-trigger").click();
  await page.locator("#account-reminders-link").click();
  await expect(page.locator("#reminders-title")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
}

test("US1: the account menu lists Reminders before Install app and Export my data", async ({ page }) => {
  await signIn(page, persona());
  await page.locator("#account-menu-trigger").click();
  const ids = await page.locator("#account-menu-panel .account-action").evaluateAll((nodes) => nodes.map((n) => n.id));
  expect(ids.indexOf("account-reminders-link")).toBeGreaterThanOrEqual(0);
  expect(ids[ids.indexOf("account-reminders-link") + 1]).toBe("account-sign-in-methods-link");
  expect(ids[ids.indexOf("account-reminders-link") + 2]).toBe("account-install-button");
  expect(ids[ids.indexOf("account-reminders-link") + 3]).toBe("account-export-link");
});

test("US1: turn on, keep 19:00, save in four interactions", async ({ page }) => {
  await signIn(page, persona());

  // Interactions: menu trigger, Reminders link, On, Save (SC-001)
  await openFromMenu(page);
  await expect(page.locator("#reminders")).toHaveAttribute("data-state", "off-never");
  await expect(page.locator("#reminders-enabled-off")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#reminders-time")).toHaveCount(0);

  await page.locator("#reminders-enabled-on").click();
  await expect(page.locator("#reminders-time")).toHaveValue("19:00");
  await expect(page.locator("#reminders-zone")).toContainText("America/Sao Paulo");

  await page.locator("#reminders-save").click();
  await expect(page.locator("#reminders-status")).toContainText("Reminders on, at 19:00 (America/Sao Paulo).");
  await expect(page.locator("#reminders")).toHaveAttribute("data-state", "on");
});

test("US1: turning off keeps the time and the zone", async ({ page }) => {
  await signIn(page, persona());
  await openFromMenu(page);

  await page.locator("#reminders-enabled-on").click();
  await page.locator("#reminders-time").selectOption("07:30");
  await page.locator("#reminders-save").click();
  await expect(page.locator("#reminders-status")).toContainText("07:30");

  await page.locator("#reminders-enabled-off").click();
  await page.locator("#reminders-save").click();
  await expect(page.locator("#reminders-status")).toContainText("Reminders off.");
  await expect(page.locator("#reminders")).toHaveAttribute("data-state", "off");

  await page.reload();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#reminders-enabled-on").click();
  await expect(page.locator("#reminders-time")).toHaveValue("07:30");
  await expect(page.locator("#reminders-zone")).toContainText("America/Sao Paulo");
});

test("US1: the screen works with the keyboard alone", async ({ page }) => {
  await signIn(page, persona());
  await page.goto("/account/reminders");
  await expect(page.locator(".phx-connected").first()).toBeVisible();

  await page.locator("#reminders-enabled-on").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#reminders-enabled-on")).toHaveAttribute("aria-pressed", "true");

  await page.locator("#reminders-save").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#reminders-status")).toContainText("Reminders on");
});

test.describe("US4: time zone", () => {
  test.use({ timezoneId: "America/Sao_Paulo" });

  test("a device in another zone is offered, and accepting switches the saved zone", async ({ page, browser }) => {
    const user = persona();
    await signIn(page, user);
    await openFromMenu(page);
    await page.locator("#reminders-enabled-on").click();
    await page.locator("#reminders-save").click();
    await expect(page.locator("#reminders-status")).toContainText("America/Sao Paulo");
    await expect(page.locator("#reminders-zone-offer")).toHaveCount(0);

    // The same account from a device in Tokyo
    const storage = await page.context().storageState();
    const tokyo = await browser.newContext({ storageState: storage, locale: "en-US", timezoneId: "Asia/Tokyo" });
    const tokyoPage = await tokyo.newPage();
    await tokyoPage.goto("/account/reminders");
    await expect(tokyoPage.locator(".phx-connected").first()).toBeVisible();
    await expect(tokyoPage.locator("#reminders-zone")).toContainText("America/Sao Paulo");
    await expect(tokyoPage.locator("#reminders-zone-offer")).toContainText("Asia/Tokyo");

    await tokyoPage.locator("#reminders-use-device-zone").click();
    await expect(tokyoPage.locator("#reminders-status")).toContainText("Time zone changed to Asia/Tokyo.");
    await expect(tokyoPage.locator("#reminders-zone")).toContainText("Asia/Tokyo");
    await expect(tokyoPage.locator("#reminders-zone-offer")).toHaveCount(0);
    await tokyo.close();
  });

  test("keeping the saved zone leaves the offer in place and the zone unchanged", async ({ page, browser }) => {
    await signIn(page, persona());
    await openFromMenu(page);
    await page.locator("#reminders-enabled-on").click();
    await page.locator("#reminders-save").click();
    await expect(page.locator("#reminders-status")).toContainText("Reminders on");

    const storage = await page.context().storageState();
    const tokyo = await browser.newContext({ storageState: storage, locale: "en-US", timezoneId: "Asia/Tokyo" });
    const tokyoPage = await tokyo.newPage();
    await tokyoPage.goto("/account/reminders");
    await expect(tokyoPage.locator(".phx-connected").first()).toBeVisible();
    await tokyoPage.locator("#reminders-time").selectOption("06:00");
    await tokyoPage.locator("#reminders-save").click();
    await expect(tokyoPage.locator("#reminders-status")).toContainText("Reminders on, at 06:00 (America/Sao Paulo).");
    await expect(tokyoPage.locator("#reminders-zone")).toContainText("America/Sao Paulo");
    await tokyo.close();
  });
});
