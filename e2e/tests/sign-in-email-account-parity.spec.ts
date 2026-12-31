import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { readFile } from "node:fs/promises";
import { test } from "../support/sign-in-place";
import { dismissWelcome } from "../support/auth";
import { openGallery, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 066 US8: an email account signs out, exports, deletes and shows its method like a Google account.

type Email = { to: string[]; text: string };

function address(label: string) {
  return `${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.com`;
}

/** The link of the newest message sent to `email`, waiting for the queue to deliver it. */
async function linkFor(
  request: APIRequestContext,
  email: string,
): Promise<string> {
  let link: string | undefined;
  await expect
    .poll(
      async () => {
        const response = await request.get("/__test__/reminders/mailbox");
        const { emails } = (await response.json()) as { emails: Email[] };
        const mine = emails.filter((message) => message.to.includes(email));
        link = mine
          .at(-1)
          ?.text.match(/https?:\/\/\S+\/auth\/email\/open\?token=\S+/)?.[0];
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
  await expect(page.locator("#email-sent")).toBeVisible();
}

function inPath(link: string) {
  const url = new URL(link);
  return url.pathname + url.search;
}

/** Creates an email account for a new address and ends signed in on the Plan with `name`. */
async function createAccount(
  page: Page,
  request: APIRequestContext,
  label: string,
  name: string,
) {
  const email = address(label);
  await requestLink(page, email);
  await page.goto(inPath(await linkFor(request, email)));
  await expect(page).toHaveURL(/\/account\/name/);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#display-name-input").fill(name);
  await page.locator("#display-name-save").click();
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);
  return email;
}

test.use({ locale: "en-US" });

test("US8-1: the menu shows the name, the address and the method Email", async ({
  page,
  request,
}) => {
  const email = await createAccount(page, request, "menu", "Ana Menu");

  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-name")).toHaveText("Ana Menu");
  await expect(page.locator("#account-email")).toHaveText(email);
  await expect(page.locator("#account-provider")).toHaveText("Email");
  await expect(page.locator("#account-photo")).toHaveCount(0);
  await expect(page.locator("#sign-out")).toBeVisible();

  await page.locator("#sign-out").click();
  await expect(page).toHaveURL(/\/sign-in/);
  await page.goto("/plan");
  await expect(page).toHaveURL(/\/sign-in/);
});

test("US8-2: the export holds the method, the address and the name", async ({
  page,
  request,
}) => {
  const email = await createAccount(page, request, "export", "Ana Export");

  await page.goto("/account/export");
  const [download] = await Promise.all([
    page.waitForEvent("download"),
    page.locator("#data-export-submit").click(),
  ]);
  const doc = JSON.parse(await readFile((await download.path())!, "utf8")) as {
    account: {
      sign_in_methods: { kind: string; email: string; added_at: string }[];
      email: string;
      name: string;
    };
  };

  expect(doc.account.sign_in_methods.map((m) => [m.kind, m.email])).toEqual([
    ["email", email],
  ]);
  expect(doc.account.email).toBe(email);
  expect(doc.account.name).toBe("Ana Export");
});

test("US8-3: deleting the account erases it and a new link for the address starts at the name step", async ({
  page,
  request,
}) => {
  const email = await createAccount(page, request, "delete", "Ana Delete");
  await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }]);

  await page.goto("/account/delete");
  await expect(page.locator(".phx-connected")).toBeVisible();
  await page.locator("#account-delete-confirmation").fill("DELETE");
  await expect(page.locator("#account-delete-submit")).toBeEnabled();
  await page.locator("#account-delete-submit").click();
  await expect(page).toHaveURL(/\/sign-in$/);
  await expect(page.locator("#notice-account-deleted")).toBeVisible();

  // The deletion also erased the address's limit records, so no 60-second wait applies.
  await requestLink(page, email);
  await page.goto(inPath(await linkFor(request, email)));
  await expect(page).toHaveURL(/\/account\/name/);
  await expect(page.locator("#display-name-form")).toBeVisible();

  // A new, empty account: no plan survived.
  await page.locator("#display-name-input").fill("Ana Again");
  await page.locator("#display-name-save").click();
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);
  await expect(page.locator("#account-menu-trigger")).toContainText(
    "Ana Again",
  );
});

test("US8-4: the address never appears on a published plan or in the gallery", async ({
  page,
  request,
  browser,
}) => {
  const word = `parity${Date.now()}`;
  const email = await createAccount(page, request, "gal", "Ana Gallery");

  const planId = await seedPlan(page, [
    { day: 1, count: 1, duration_minutes: 20 },
  ]);
  await publishPlan(page, planId, {
    title: `Plan ${word}`,
    description: `About ${word}`,
  });

  const visitorContext = await browser.newContext({ locale: "en-US" });
  const visitor = await visitorContext.newPage();
  await openGallery(visitor, `?q=${word}`);
  await expect(visitor.locator("#gallery_plans > li")).toHaveCount(1);
  await expect(visitor.locator("#gallery_plans")).toContainText("Ana Gallery");
  expect(await visitor.content()).not.toContain(email);

  await visitor.locator("#gallery_plans > li a").first().click();
  await expect(visitor.locator("body")).toContainText("Ana Gallery");
  expect(await visitor.content()).not.toContain(email);
  await visitorContext.close();
});
