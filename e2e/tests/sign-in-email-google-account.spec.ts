import { expect, type APIRequestContext, type Page } from "@playwright/test";
import { test } from "../support/sign-in-place";
import { openConsent, fillConsent, dismissWelcome } from "../support/auth";

// 066 US4: a link for an address held only by a Google account creates nothing, signs nobody in
// and offers "Continue with Google" (scenarios 1-5).

type Email = { to: string[]; text: string };

function address(label: string) {
  return `${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.com`;
}

async function linksTo(request: APIRequestContext, email: string): Promise<string[]> {
  const response = await request.get("/__test__/reminders/mailbox");
  const { emails } = (await response.json()) as { emails: Email[] };
  return emails
    .filter((message) => message.to.includes(email))
    .map((message) => message.text.match(/https?:\/\/\S+\/auth\/email\/open\?token=\S+/)?.[0] ?? "");
}

async function linkFor(request: APIRequestContext, email: string): Promise<string> {
  let links: string[] = [];
  await expect
    .poll(
      async () => {
        links = await linksTo(request, email);
        return links.length;
      },
      { timeout: 20_000 },
    )
    .toBeGreaterThanOrEqual(1);
  return links[0];
}

function inPath(link: string) {
  const url = new URL(link);
  return url.pathname + url.search;
}

/** Creates the simulated Google account of `email` and signs the browser out again. */
async function googleAccountThenSignOut(page: Page, email: string) {
  const popup = await openConsent(page);
  await fillConsent(popup, { sub: `e2e-${email}`, name: "Ana Google", email });
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(/\/plan$/);
  await dismissWelcome(page);
  await page.context().clearCookies();
}

test("US4-1..5: the link of a Google-held address offers Google, creates nothing and works once", async ({
  page,
  request,
}) => {
  const email = address("google");
  // The stored address is upper case; the link is asked for in upper case with spaces: the match
  // trims and lower-cases both sides.
  await googleAccountThenSignOut(page, email.toUpperCase());

  await page.goto("/sign-in?return_to=%2Fplan%2Fweek");
  await page.locator("#email-sign-in-address").fill(`  ${email.toUpperCase()} `);
  await page.locator("#email-sign-in-submit").click();
  await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
  const link = await linkFor(request, email);

  await page.goto(inPath(link));
  await expect(page.locator("#email-link-google-account")).toBeVisible();
  await expect(page.locator("#google-sign-in")).toBeVisible();
  await expect(page.locator("#google-sign-in")).toHaveAttribute("data-return-to", "/plan/week");
  await expect(page.locator("#account-menu")).toHaveCount(0);

  // Nobody is signed in: a private page sends the browser back to sign in.
  await page.goto("/plan");
  await expect(page).toHaveURL(/\/sign-in/);

  // The link was used up by the page.
  await page.goto(inPath(link));
  await expect(page.locator("#email-link-expired")).toBeVisible();
});

test("US4-2: Continue with Google runs the normal popup flow to the saved destination", async ({
  page,
  request,
}) => {
  const email = address("continuar");
  await googleAccountThenSignOut(page, email);

  await page.goto("/sign-in?return_to=%2Fprogress");
  await page.locator("#email-sign-in-address").fill(email);
  await page.locator("#email-sign-in-submit").click();
  await expect(page).toHaveURL(/\/sign-in\/email\/sent$/);
  const link = await linkFor(request, email);

  await page.goto(inPath(link));
  await expect(page.locator("#email-link-google-account")).toBeVisible();

  const [popup] = await Promise.all([page.waitForEvent("popup"), page.locator("#google-sign-in").click()]);
  await expect(popup.locator("#simulated-google-form")).toBeVisible();
  await fillConsent(popup, { sub: `e2e-${email}`, name: "Ana Google", email });
  await popup.locator("#sim-continue").click();

  await expect(page).toHaveURL(/\/progress$/);
});
