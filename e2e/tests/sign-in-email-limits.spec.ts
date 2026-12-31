import { expect, type APIRequestContext, type Browser, type BrowserContext, type Page } from "@playwright/test";
import { placeHeaders, test } from "../support/sign-in-place";

// 066 US7: the sixth link per address per hour, the twenty-first per place per hour and any link
// within 60 seconds of the previous one for the address are refused with one plain wait message,
// identical for every address. Each browser context has its own place (`x-e2e-client-ip`).

type Email = { to: string[]; text: string };

test.use({ locale: "en-US" });
test.describe.configure({ mode: "serial" });

function address(label: string) {
  return `${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.com`;
}

async function createAccount(request: APIRequestContext, email: string) {
  const response = await request.post("/__test__/sign-in/email-account", { data: { email, name: "Ana" } });
  expect(response.status()).toBe(204);
}

async function mailboxFor(request: APIRequestContext, email: string): Promise<Email[]> {
  const response = await request.get("/__test__/reminders/mailbox");
  const { emails } = (await response.json()) as { emails: Email[] };
  return emails.filter((message) => message.to.includes(email));
}

/** Moves the limit records back (links stay), so a rule's window can pass without waiting. */
async function age(request: APIRequestContext, seconds: number) {
  const response = await request.post("/__test__/sign-in/links/age", { data: { seconds, only: "requests" } });
  expect(response.status()).toBe(204);
}

async function submit(page: Page, email: string) {
  await page.goto("/sign-in");
  await page.locator("#email-sign-in-address").fill(email);
  await page.locator("#email-sign-in-submit").click();
}

async function ask(page: Page, email: string) {
  await submit(page, email);
  await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
}

async function expectRefused(page: Page, email: string, wording: RegExp) {
  await submit(page, email);
  await expect(page).not.toHaveURL(/\/sign-in\/email\/sent$/);
  const notice = page.locator("#sign-in-alert #notice-email-throttled");
  await expect(notice).toBeVisible();
  await expect(notice).toContainText(wording);
  await expect(page.locator("#email-sign-in-address")).toHaveValue(email);
}

async function newPlace(browser: Browser): Promise<BrowserContext> {
  return browser.newContext({ locale: "en-US", extraHTTPHeaders: placeHeaders() });
}

test("US7-1: the sixth link for one address in an hour is refused with the minutes wording", async ({
  page,
  request,
}) => {
  const email = address("ana");

  for (let n = 1; n <= 5; n++) {
    await ask(page, email);
    // The 60-second rule is a limit of its own: age the request before the next one.
    await age(request, 61);
  }
  await expect.poll(async () => (await mailboxFor(request, email)).length, { timeout: 20_000 }).toBeGreaterThanOrEqual(1);
  const sent = (await mailboxFor(request, email)).length;

  await expectRefused(page, email, /Too many links were asked for\. You can ask again in \d+ minutes?\./);
  // Refused means nothing is queued: the mailbox does not grow.
  await page.waitForTimeout(1500);
  expect((await mailboxFor(request, email)).length).toBe(sent);
});

test("US7-2: the twenty-first link from one place is refused, whatever the address", async ({ browser, request }) => {
  const context = await newPlace(browser);
  try {
    const page = await context.newPage();
    for (let n = 1; n <= 20; n++) {
      await ask(page, address(`place${n}`));
    }
    const twentyFirst = address("late");
    await expectRefused(page, twentyFirst, /Too many links were asked for\. You can ask again in \d+ minutes?\./);
    await page.waitForTimeout(1500);
    expect(await mailboxFor(request, twentyFirst)).toHaveLength(0);
  } finally {
    await context.close();
  }
});

test("US7-3: Send again is disabled with a visible seconds countdown, then enabled", async ({ page, request }) => {
  await page.clock.install();
  const email = address("bia");
  await ask(page, email);

  const button = page.locator("#email-send-again-submit");
  await expect(button).toBeDisabled();
  await expect(page.locator("#email-send-again")).toHaveAttribute("data-wait-seconds", /^\d+$/);
  await expect(button).toHaveText(/^Send again in \d+ s$/);
  const first = Number((await button.innerText()).match(/\d+/)![0]);
  expect(first).toBeGreaterThan(0);
  expect(first).toBeLessThanOrEqual(60);

  await page.clock.runFor(3000);
  const later = Number((await button.innerText()).match(/\d+/)![0]);
  expect(later).toBeLessThan(first);

  // The announcement goes to a status region and focus stays where it was.
  await page.locator("#email-use-another").focus();
  await page.clock.runFor(61_000);
  await expect(button).toBeEnabled();
  await expect(button).toHaveText("Send again");
  await expect(page.locator("#email-send-again-status")).toHaveText(/send the link again/i);
  await expect(page.locator("#email-use-another")).toBeFocused();

  // The server still holds the rule until the 60 seconds really passed; after that it accepts.
  await age(request, 61);
  await button.click();
  await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
  await expect(button).toBeDisabled();
});

test("US7-3b: a Send again inside the 60 seconds is refused on the sent screen", async ({ page }) => {
  await ask(page, address("cris"));

  // Without the client countdown (script off) the server enforces the same rule.
  await page.locator("#email-send-again-submit").evaluate((node: HTMLButtonElement) => {
    node.disabled = false;
  });
  await page.locator("#email-send-again-submit").click();

  await expect(page.locator("#email-sent")).toBeVisible();
  await expect(page.locator("#sign-in-alert #notice-email-throttled")).toContainText(
    /Too many links were asked for\. You can ask again in (\d+ seconds?|1 minute)\./,
  );
});

test("US7-4: an address with an account and one without get the same refusal screen", async ({ browser, request }) => {
  const known = address("conhecida");
  const unknown = address("nova");
  await createAccount(request, known);

  const contexts = [await newPlace(browser), await newPlace(browser)];
  try {
    const pages = await Promise.all(contexts.map((context) => context.newPage()));
    const emails = [known, unknown];

    // Both at the same step, so both have the same wait.
    for (let n = 1; n <= 5; n++) {
      for (const [index, page] of pages.entries()) await ask(page, emails[index]);
      await age(request, 61);
    }

    const screens = [];
    for (const [index, page] of pages.entries()) {
      await submit(page, emails[index]);
      await expect(page.locator("#notice-email-throttled")).toBeVisible();
      const mask = (value: string) => value.split(emails[index]).join("ADDRESS");
      screens.push({
        status: await page.locator("#notice-email-throttled").innerText(),
        text: mask(await page.locator("main").innerText()),
        tree: mask(await page.locator("main").ariaSnapshot()),
      });
    }

    expect(screens[1]).toEqual(screens[0]);
  } finally {
    await Promise.all(contexts.map((context) => context.close()));
  }
});

test("US7-5: after the hour has passed a request is accepted again", async ({ page, request }) => {
  const email = address("duda");
  for (let n = 1; n <= 5; n++) {
    await ask(page, email);
    await age(request, 61);
  }
  await expectRefused(page, email, /Too many links were asked for/);

  await age(request, 3600);
  await ask(page, email);
  await expect(page.locator("#email-sent")).toBeVisible();
});
