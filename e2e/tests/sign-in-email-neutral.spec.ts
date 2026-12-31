import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { placeHeaders, test } from "../support/sign-in-place";

// 066 US6: the screen after asking is the same for every well-formed address; a malformed address
// is refused with the value kept and nothing sent.

type Email = { to: string[]; text: string };

function address(label: string) {
  return `${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.com`;
}

async function createAccount(request: APIRequestContext, email: string) {
  const response = await request.post("/__test__/sign-in/email-account", { data: { email } });
  expect(response.status()).toBe(204);
}

async function mailboxFor(request: APIRequestContext, email: string): Promise<Email[]> {
  const response = await request.get("/__test__/reminders/mailbox");
  const { emails } = (await response.json()) as { emails: Email[] };
  return emails.filter((message) => message.to.includes(email));
}

async function ask(page: Page, email: string) {
  await page.goto("/sign-in");
  await page.locator("#email-sign-in-address").fill(email);
  await page.locator("#email-sign-in-submit").click();
  await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
  await expect(page.locator("#email-sent")).toBeVisible();
}

/** What a person (or a screen reader) gets from the sent screen: its tree and its visible text. */
async function sentScreen(page: Page) {
  return {
    tree: await page.locator("body").ariaSnapshot(),
    text: await page.locator("body").innerText(),
    title: await page.title(),
  };
}

for (const { name, locale } of [
  { name: "English", locale: "en-US" },
  { name: "Portuguese", locale: "pt-BR" },
]) {
  test.describe(`US6-1 ${name}`, () => {
    test.use({ locale });

    test(`the sent screen is identical for an account address and a new one (${name})`, async ({
      browser,
      request,
    }) => {
      const known = address("conhecida");
      const unknown = address("nova");
      await createAccount(request, known);

      const screens = [];
      for (const email of [known, unknown]) {
        const context = await browser.newContext({ locale, extraHTTPHeaders: placeHeaders() });
        try {
          const page = await context.newPage();
          await ask(page, email);
          const screen = await sentScreen(page);
          expect(screen.text).not.toContain(email);
          expect(screen.tree).not.toContain(email);
          screens.push(screen);
        } finally {
          await context.close();
        }
      }

      expect(screens[1]).toEqual(screens[0]);
    });
  });
}

test.describe("US6-2", () => {
  test.use({ locale: "en-US" });

  test("a malformed address shows the error with the value kept and sends nothing", async ({
    page,
    request,
  }) => {
    const typed = `not-an-address-${Date.now()}`;
    await page.goto("/sign-in");
    // The browser's own check would stop the post; this is the server's answer to one that gets through.
    await page.locator("#email-sign-in-form").evaluate((form) => ((form as HTMLFormElement).noValidate = true));
    await page.locator("#email-sign-in-address").fill(typed);
    await page.locator("#email-sign-in-submit").click();

    await expect(page).toHaveURL(/\/sign-in\/email$/);
    await expect(page.locator("#sign-in-alert #notice-email-invalid")).toBeVisible();
    await expect(page.locator("#sign-in-alert")).toHaveAttribute("role", "alert");
    await expect(page.locator("#email-sign-in-address")).toHaveValue(typed);
    await expect(page.locator("#email-sign-in-address")).toHaveAttribute("aria-invalid", "true");
    await expect(page.locator("#email-sent")).toHaveCount(0);

    // Nothing was queued: give the queue a moment, then the mailbox is still empty.
    await page.waitForTimeout(1500);
    const response = await request.get("/__test__/reminders/mailbox");
    const { emails } = (await response.json()) as { emails: Email[] };
    expect(emails.filter((message) => message.to.some((to) => to.includes(typed)))).toEqual([]);
    expect(await mailboxFor(request, typed)).toEqual([]);
  });

  test("a refused address can be corrected and sent from the same screen", async ({ page }) => {
    const email = address("corrigida");
    await page.goto("/sign-in");
    await page.locator("#email-sign-in-form").evaluate((form) => ((form as HTMLFormElement).noValidate = true));
    await page.locator("#email-sign-in-address").fill("ana@example");
    await page.locator("#email-sign-in-submit").click();
    await expect(page.locator("#notice-email-invalid")).toBeVisible();

    await page.locator("#email-sign-in-address").fill(email);
    await page.locator("#email-sign-in-submit").click();
    await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
  });

  test("US6-3: offline, the offline notice shows and the address stays in the field", async ({
    page,
    context,
  }) => {
    const email = address("offline");
    await page.goto("/sign-in");
    await page.locator("#email-sign-in-address").fill(email);

    await context.setOffline(true);
    try {
      await page.locator("#email-sign-in-submit").click();
      await expect(page.locator("#notice-email-offline")).toBeVisible();
      await expect(page.locator("#email-sign-in-address")).toHaveValue(email);
      await expect(page).toHaveURL(/\/sign-in$/);
    } finally {
      await context.setOffline(false);
    }
  });
});
