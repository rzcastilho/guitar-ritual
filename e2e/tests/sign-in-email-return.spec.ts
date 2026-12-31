import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { ageSession } from "../support/auth";

// 066 US1: an existing email account asks for a link on /sign-in, opens it in the same browser and
// is signed in at the destination or the Plan. The message is read from the capture mailbox.

type Email = { to: string[]; text: string };

function address(label: string) {
  return `${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.com`;
}

async function createAccount(request: APIRequestContext, email: string) {
  const response = await request.post("/__test__/sign-in/email-account", { data: { email, name: "Ana" } });
  expect(response.status()).toBe(204);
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

test.use({ locale: "en-US" });

test("US1-1: the link opened in the same browser signs in at the Plan", async ({ page, request }) => {
  const email = address("ana");
  await createAccount(request, email);

  await requestLink(page, email);
  await expect(page.locator("body")).not.toContainText(email);

  const link = await linkFor(request, email);
  await page.goto(inPath(link));

  await expect(page).toHaveURL(/\/plan$/);
  await expect(page.locator("body")).toHaveAttribute("data-user-id", /.+/);
});

test("US1-2: asking from a restricted address returns to it after the link", async ({ page, request }) => {
  const email = address("bia");
  await createAccount(request, email);

  await page.goto("/exercises");
  await expect(page).toHaveURL(/\/sign-in\?return_to=%2Fexercises$/);
  await expect(page.locator("#notice-restricted")).toBeVisible();

  await page.locator("#email-sign-in-address").fill(email);
  await page.locator("#email-sign-in-submit").click();
  await expect(page.locator("#email-sent")).toBeVisible();

  await page.goto(inPath(await linkFor(request, email)));
  await expect(page).toHaveURL(/\/exercises$/);
});

test("US1-3: the session lasts 14 days of inactivity, like a Google session", async ({ page, request }) => {
  const email = address("caio");
  await createAccount(request, email);
  await requestLink(page, email);
  await page.goto(inPath(await linkFor(request, email)));
  await expect(page).toHaveURL(/\/plan$/);

  await ageSession(page, 13 * 24 * 60);
  await page.goto("/exercises");
  await expect(page).toHaveURL(/\/exercises$/);

  await ageSession(page, 14 * 24 * 60 + 1);
  await page.goto("/exercises");
  await expect(page).toHaveURL(/\/sign-in\?return_to=%2Fexercises$/);
});

test("US1-4: Sign out ends this session and /sign-in offers both ways again", async ({ page, request }) => {
  const email = address("dani");
  await createAccount(request, email);
  await requestLink(page, email);
  await page.goto(inPath(await linkFor(request, email)));
  await expect(page).toHaveURL(/\/plan$/);

  await page.locator("#account-menu-trigger").click();
  await page.locator("#sign-out").click();
  await expect(page).toHaveURL(/\/sign-in/);
  await expect(page.locator("#google-sign-in")).toBeVisible();
  await expect(page.locator("#email-sign-in-form")).toBeVisible();
});
