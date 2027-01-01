import { test, expect, type Page } from "@playwright/test";
import { dismissWelcome, signIn } from "../support/auth";
import { openShop, setTrial } from "../support/billing";
import { linkPathFor, newAddress, ownPlace, requestLink } from "../support/email-sign-in";

// 072 US1: a new account starts with 14 days of Pro and no card. The shop is open before the person
// signs in; the account menu says "Pro trial, N days left" (the end date in the last three days) and
// links to the plans page, where the sentence about the end date stands above the buttons.

const DAY = 86_400_000;

function persona() {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `trial-${id}`, email: `trial-${id}@example.com`, name: "Trial Tester" };
}

async function openMenu(page: Page) {
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-panel")).toBeVisible();
}

test.describe("in English", () => {
  test.use({ locale: "en-US" });

  test("a Google sign-up starts 14 days of Pro and asks for no payment", async ({ page }) => {
    await openShop(page);
    await signIn(page, persona());
    await dismissWelcome(page);

    await openMenu(page);
    const line = page.locator("#account-menu-trial");
    await expect(line).toContainText("14 days left");
    await expect(line).toHaveAccessibleName(/Pro trial, 14 days left/);
    await expect(page.locator("#account-menu-pro")).toHaveCount(0);
    await expect(page.locator("#account-menu-trial-end")).toHaveCount(0);
    await expect(page.locator("#continue-to-payment, #age-confirmed")).toHaveCount(0);
  });

  test("an email sign-up starts the same trial", async ({ page, request }) => {
    await openShop(page);
    await ownPlace(page);
    const address = newAddress("trial-email");
    await requestLink(page, address);
    await page.goto(await linkPathFor(request, address));
    await expect(page).toHaveURL(/\/account\/name/);
    await page.locator("#display-name-input").fill("Email Tester");
    await page.locator("#display-name-save").click();
    await expect(page).toHaveURL(/\/plan$/);
    await dismissWelcome(page);

    await openMenu(page);
    await expect(page.locator("#account-menu-trial")).toContainText("14 days left");
  });

  test("the count goes down, the end date shows in the last three days, and the line leads to the plans page", async ({ page }) => {
    await openShop(page);
    await signIn(page, persona());
    await dismissWelcome(page);

    await setTrial(page, "running", new Date(Date.now() - 5 * DAY));
    await page.reload();
    await openMenu(page);
    await expect(page.locator("#account-menu-trial")).toContainText("9 days left");
    await expect(page.locator("#account-menu-trial-end")).toHaveCount(0);

    await setTrial(page, "running", new Date(Date.now() - 11 * DAY));
    await page.reload();
    await openMenu(page);
    await expect(page.locator("#account-menu-trial")).toContainText("3 days left");
    await expect(page.locator("#account-menu-trial-end")).toContainText("Ends on");

    await page.locator("#account-menu-trial").click();
    await expect(page).toHaveURL(/\/account\/pro$/);
    await expect(page.locator("#pro-trial-note")).toContainText("Your trial ends on");
    await expect(page.locator("#pro-trial-note")).toContainText("Your paid period starts today");
  });

  test("the last day reads in the singular", async ({ page }) => {
    await openShop(page);
    await signIn(page, persona());
    await dismissWelcome(page);

    await setTrial(page, "running", new Date(Date.now() - 13 * DAY - DAY / 2));
    await page.reload();
    await openMenu(page);
    await expect(page.locator("#account-menu-trial")).toContainText("1 day left");
  });
});

test.describe("in Portuguese", () => {
  test.use({ locale: "pt-BR" });

  test("the line is in Portuguese with the right plural", async ({ page }) => {
    await openShop(page);
    await signIn(page, persona());
    await dismissWelcome(page);

    await openMenu(page);
    await expect(page.locator("#account-menu-trial")).toContainText("14 dias restantes");

    await setTrial(page, "running", new Date(Date.now() - 13 * DAY - DAY / 2));
    await page.reload();
    await openMenu(page);
    await expect(page.locator("#account-menu-trial")).toContainText("1 dia restante");
  });
});
