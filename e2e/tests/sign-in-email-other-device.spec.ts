import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { placeHeaders, test } from "../support/sign-in-place";

// 066 US5: a link opened in a browser other than the one that asked shows a confirmation page and
// signs in only after the button; loading the page never uses the link.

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

async function requestLink(page: Page, email: string) {
  await page.goto("/sign-in");
  await page.locator("#email-sign-in-address").fill(email);
  await page.locator("#email-sign-in-submit").click();
  await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
}

function inPath(link: string) {
  const url = new URL(link);
  return url.pathname + url.search;
}

test.use({ locale: "en-US" });

test("US5-1: another browser is asked to confirm and reloading does not use the link", async ({
  page,
  browser,
  request,
}) => {
  const email = address("ana");
  await createAccount(request, email);
  await requestLink(page, email);
  const path = inPath(await linkFor(request, email));

  const other = await browser.newContext({ locale: "en-US" });
  try {
    const second = await other.newPage();
    await second.goto(path);

    await expect(second.locator("#email-link-confirm")).toBeVisible();
    await expect(second.locator("#email-link-confirm-title")).toHaveText("Sign in on this device?");
    await expect(second.locator("body")).not.toContainText(email);
    await expect(second.locator("body")).not.toHaveAttribute("data-user-id", /.+/);

    await second.reload();
    await second.reload();
    await expect(second.locator("#email-link-confirm-submit")).toBeVisible();
    await expect(second.locator("body")).not.toHaveAttribute("data-user-id", /.+/);

    // Reading the page used nothing: the asking browser still signs in with the same link.
    await page.goto(path);
    await expect(page).toHaveURL(/\/plan$/);
  } finally {
    await other.close();
  }
});

test("US5-2: the button signs in the other browser and not the asking one", async ({ page, browser, request }) => {
  const email = address("bia");
  await createAccount(request, email);
  await requestLink(page, email);
  const path = inPath(await linkFor(request, email));

  const other = await browser.newContext({ locale: "en-US" });
  try {
    const second = await other.newPage();
    await second.goto(path);
    await second.locator("#email-link-confirm-submit").click();

    await expect(second).toHaveURL(/\/plan$/);
    await expect(second.locator("body")).toHaveAttribute("data-user-id", /.+/);

    await page.goto("/plan");
    await expect(page).toHaveURL(/\/sign-in/);
    await expect(page.locator("body")).not.toHaveAttribute("data-user-id", /.+/);

    // The link was used once: asking again for it shows the expired page.
    await page.goto(path);
    await expect(page.locator("#email-link-expired")).toBeVisible();
  } finally {
    await other.close();
  }
});

test("US5-3: a browser with no cookies counts as another device", async ({ request, browser }) => {
  const email = address("cris");
  await createAccount(request, email);

  const asking = await browser.newContext({ locale: "en-US", extraHTTPHeaders: placeHeaders() });
  const fresh = await browser.newContext({ locale: "en-US" });
  try {
    const page = await asking.newPage();
    await requestLink(page, email);
    const path = inPath(await linkFor(request, email));

    await asking.clearCookies();

    const second = await fresh.newPage();
    await second.goto(path);
    await expect(second.locator("#email-link-confirm")).toBeVisible();

    // The asking browser lost its cookies, so it is another device too.
    await page.goto(path);
    await expect(page.locator("#email-link-confirm")).toBeVisible();
  } finally {
    await asking.close();
    await fresh.close();
  }
});

test("US5-4: Not now leaves signed out and the link still works for the asking browser", async ({
  page,
  browser,
  request,
}) => {
  const email = address("duda");
  await createAccount(request, email);
  await requestLink(page, email);
  const path = inPath(await linkFor(request, email));

  const other = await browser.newContext({ locale: "en-US" });
  try {
    const second = await other.newPage();
    await second.goto(path);
    await second.locator("#email-link-leave").click();

    await expect(second).not.toHaveURL(/\/auth\/email\/open/);
    await expect(second.locator("body")).not.toHaveAttribute("data-user-id", /.+/);
  } finally {
    await other.close();
  }

  await page.goto(path);
  await expect(page).toHaveURL(/\/plan$/);
  await expect(page.locator("body")).toHaveAttribute("data-user-id", /.+/);
});
