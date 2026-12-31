import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { dismissWelcome } from "../support/auth";
import { openGallery, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 066 US2: the link of an address with no account creates exactly one account and leads to the
// display name step, which gates every signed-in screen until a valid name is saved.

type Email = { to: string[]; text: string };

function address(label: string) {
  return `${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.com`;
}

/** The link of the newest message sent to `email`, waiting for the queue to deliver it. */
async function linkFor(request: APIRequestContext, email: string): Promise<string> {
  let link: string | undefined;
  await expect
    .poll(
      async () => {
        const response = await request.get("/__test__/reminders/mailbox");
        const { emails } = (await response.json()) as { emails: Email[] };
        const mine = emails.filter((message) => message.to.includes(email));
        link = mine.at(-1)?.text.match(/https?:\/\/\S+\/auth\/email\/open\?token=\S+/)?.[0];
        return link;
      },
      { timeout: 20_000 },
    )
    .toBeTruthy();
  return link!;
}

/** The 60-second rule: ages the limit records so the same address can ask again at once. */
async function ageRequests(request: APIRequestContext, seconds = 61) {
  const response = await request.post("/__test__/sign-in/links/age", { data: { seconds, only: "requests" } });
  expect(response.status()).toBe(204);
}

async function requestLink(page: Page, email: string, url = "/sign-in") {
  await page.goto(url);
  await page.locator("#email-sign-in-address").fill(email);
  await page.locator("#email-sign-in-submit").click();
  await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
  await expect(page.locator("#email-sent")).toBeVisible();
}

function inPath(link: string) {
  const url = new URL(link);
  return url.pathname + url.search;
}

/** Asks for a link for a new address and opens it in the same browser: the name step. */
async function startNewAccount(page: Page, request: APIRequestContext, label: string, url = "/sign-in") {
  const email = address(label);
  await requestLink(page, email, url);
  await page.goto(inPath(await linkFor(request, email)));
  await expect(page).toHaveURL(/\/account\/name/);
  await expect(page.locator("#display-name-form")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  return email;
}

async function saveName(page: Page, name: string) {
  await page.locator("#display-name-input").fill(name);
  await page.locator("#display-name-save").click();
}

test.use({ locale: "en-US" });

test("US2-1: the first link opens the name step with only Sign out offered", async ({ page, request }) => {
  await startNewAccount(page, request, "nova");

  await expect(page.locator("#sign-out")).toBeVisible();
  await expect(page.locator("#account-menu")).toHaveCount(0);
  await expect(page.locator("#top-bar nav")).toHaveCount(0);
});

test("US2-2: every signed-in screen leads back to the name step, public pages stay public", async ({ page, request }) => {
  await startNewAccount(page, request, "gate");

  for (const path of ["/plan", "/progress", "/practice", "/exercises", "/account/export", "/account/delete"]) {
    await page.goto(path);
    await expect(page).toHaveURL(/\/account\/name\?return_to=/);
    await expect(page.locator("#display-name-form")).toBeVisible();
  }

  for (const path of ["/gallery", "/terms", "/privacy"]) {
    await page.goto(path);
    await expect(page).toHaveURL(new RegExp(`${path}$`));
    await expect(page.locator("#account-menu")).toHaveCount(0);
  }
  await page.goto("/gallery");
  await expect(page.locator("#visitor-sign-in")).toBeVisible();
});

test("US2-3: names that are empty, too long or shaped like an address are refused", async ({ page, request }) => {
  await startNewAccount(page, request, "invalid");

  for (const name of ["", "a".repeat(61), "ana@example.com"]) {
    await saveName(page, name);
    await expect(page.locator("#display-name-error")).not.toBeEmpty();
    await expect(page.locator("#display-name-input")).toHaveAttribute("aria-invalid", "true");
    await expect(page).toHaveURL(/\/account\/name/);
  }
});

test("US2-4: a valid name lands on the restricted destination", async ({ page, request }) => {
  await page.goto("/exercises");
  await expect(page).toHaveURL(/\/sign-in\?return_to=%2Fexercises$/);
  await startNewAccount(page, request, "dest", page.url());

  await saveName(page, "Ana Maria");
  await expect(page).toHaveURL(/\/exercises$/);
  await dismissWelcome(page);
  await expect(page.locator(".account-menu-name")).toHaveText("Ana Maria");
});

test("US2-5: the menu and a published plan show the name and never the address", async ({ page, request, browser }) => {
  const word = `nome${Date.now()}`;
  const email = await startNewAccount(page, request, "publica");
  await saveName(page, "Ana Pública");
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);

  // The menu names the account; the address is only in the owner's own menu panel (spec Q&A).
  await expect(page.locator(".account-menu-name")).toHaveText("Ana Pública");
  await expect(page.locator("#account-name")).toHaveText("Ana Pública");

  const planId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }]);
  await publishPlan(page, planId, { title: `Plan ${word}`, description: `About ${word}` });

  // Other people see the name and never the address.
  const visitorContext = await browser.newContext({ locale: "en-US" });
  const visitor = await visitorContext.newPage();
  await openGallery(visitor, `?q=${word}`);
  await expect(visitor.locator("#gallery_plans > li")).toHaveCount(1);
  await expect(visitor.locator("#gallery_plans")).toContainText("Ana Pública");
  await expect(visitor.locator("body")).not.toContainText(email);
  await visitor.locator("#gallery_plans > li a").first().click();
  await expect(visitor.locator("body")).toContainText("Ana Pública");
  expect(await visitor.content()).not.toContain(email);
  await visitorContext.close();
});

test("US2-6: two tabs opening the two links in turn leave one account", async ({ page, request, context }) => {
  const email = address("duas");
  await requestLink(page, email);
  const first = await linkFor(request, email);

  // A second request replaces the first link: only the newest one signs in.
  await ageRequests(request);
  await requestLink(page, email);
  await expect
    .poll(async () => {
      const response = await request.get("/__test__/reminders/mailbox");
      const { emails } = (await response.json()) as { emails: Email[] };
      return emails.filter((message) => message.to.includes(email)).length;
    })
    .toBe(2);
  const second = await linkFor(request, email);
  expect(second).not.toBe(first);

  const other = await context.newPage();
  await other.goto(inPath(first));
  await expect(other.locator("#email-link-expired")).toBeVisible();

  await page.goto(inPath(second));
  await expect(page).toHaveURL(/\/account\/name/);
  await other.close();
});

test("US2-7: an abandoned name step returns to the same step with a new link", async ({ page, request }) => {
  const email = await startNewAccount(page, request, "volta");

  await page.locator("#sign-out").click();
  await expect(page).toHaveURL(/\/sign-in/);

  await ageRequests(request);
  await requestLink(page, email);
  await page.goto(inPath(await linkFor(request, email)));
  await expect(page).toHaveURL(/\/account\/name/);
  await expect(page.locator("#display-name-form")).toBeVisible();
});
