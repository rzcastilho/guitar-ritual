import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";

// 066 US3: a used, expired, replaced or invented link shows one page with a working
// "Send me another link".

type Email = { to: string[]; text: string };

function address(label: string) {
  return `${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.com`;
}

async function sentTo(request: APIRequestContext, email: string): Promise<string[]> {
  const response = await request.get("/__test__/reminders/mailbox");
  const { emails } = (await response.json()) as { emails: Email[] };
  return emails
    .filter((message) => message.to.includes(email))
    .map((message) => message.text.match(/https?:\/\/\S+\/auth\/email\/open\?token=\S+/)?.[0] ?? "");
}

/** The link of the `count`-th message sent to `email`, waiting for the queue to deliver it. */
async function linkFor(request: APIRequestContext, email: string, count = 1): Promise<string> {
  let links: string[] = [];
  await expect
    .poll(
      async () => {
        links = await sentTo(request, email);
        return links.length;
      },
      { timeout: 20_000 },
    )
    .toBeGreaterThanOrEqual(count);
  return links[count - 1];
}

function inPath(link: string) {
  const url = new URL(link);
  return url.pathname + url.search;
}

async function requestLink(page: Page, email: string) {
  await page.goto("/sign-in");
  await page.locator("#email-sign-in-address").fill(email);
  await page.locator("#email-sign-in-submit").click();
  await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
}

async function createAccount(request: APIRequestContext, email: string) {
  const response = await request.post("/__test__/sign-in/email-account", { data: { email } });
  expect(response.status()).toBe(204);
}

/**
 * Ages `email`'s link only, so tests running in parallel keep their own live links. Without an
 * address it ages the limit records only (the 60-second rule), which can only relax a limit.
 */
async function age(request: APIRequestContext, seconds: number, email?: string) {
  const data = email ? { seconds, email } : { seconds, only: "requests" };
  const response = await request.post("/__test__/sign-in/links/age", { data });
  expect(response.status()).toBe(204);
}

async function expectExpiredPage(page: Page) {
  await expect(page.locator("#email-link-expired")).toBeVisible();
  await expect(page.locator("#email-link-expired-title")).toBeVisible();
  await expect(page.locator("#email-link-send-another")).toBeVisible();
  await expect(page.locator("body")).not.toContainText("@example.com");
}

async function expectAskAgain(page: Page) {
  await page.locator("#email-link-send-another").click();
  await expect(page).toHaveURL(/\/sign-in\?link=expired/);
  await expect(page.locator("#sign-in-notice #notice-link-expired")).toBeVisible();
  await expect(page.locator("#email-sign-in-address")).toBeFocused();
}

test("US3-1: a link opened a second time shows the expired page", async ({ page, request, context }) => {
  const email = address("usado");
  await createAccount(request, email);
  await requestLink(page, email);
  const link = await linkFor(request, email);

  await page.goto(inPath(link));
  await expect(page).toHaveURL(/\/plan/);

  const other = await context.browser()!.newContext();
  const stranger = await other.newPage();
  await stranger.goto(inPath(link));
  await expectExpiredPage(stranger);
  await expectAskAgain(stranger);
  await other.close();
});

test("US3-2: a link opened after fifteen minutes shows the expired page", async ({ page, request }) => {
  const email = address("velho");
  await createAccount(request, email);
  await requestLink(page, email);
  const link = await linkFor(request, email);

  await age(request, 901, email);
  await page.goto(inPath(link));
  await expectExpiredPage(page);
  await expectAskAgain(page);
});

test("US3-3: an older link after a newer one shows the expired page and the newer one works", async ({
  page,
  request,
}) => {
  const email = address("trocado");
  await createAccount(request, email);
  await requestLink(page, email);
  const first = await linkFor(request, email);

  // The 60-second rule: age the first request before asking again.
  await age(request, 61);
  await requestLink(page, email);
  const second = await linkFor(request, email, 2);
  expect(second).not.toBe(first);

  await page.goto(inPath(first));
  await expectExpiredPage(page);

  await page.goto(inPath(second));
  await expect(page).toHaveURL(/\/plan/);
});

test("US3-4: an invented or malformed link shows the expired page", async ({ page }) => {
  await page.goto("/auth/email/open?token=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa");
  await expectExpiredPage(page);
  const invented = await page.locator("main, body").first().innerHTML();

  await page.goto("/auth/email/open?token=");
  await expectExpiredPage(page);
  await page.goto("/auth/email/open");
  await expectExpiredPage(page);
  await expectAskAgain(page);

  // US3-5: the same page whatever the reason (the CSRF token aside).
  await page.goto("/auth/email/open?token=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb");
  const another = await page.locator("main, body").first().innerHTML();
  expect(another.replace(/csrf[^"]*"/g, "")).toBe(invented.replace(/csrf[^"]*"/g, ""));
});
