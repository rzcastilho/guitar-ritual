import { test, expect, type APIRequestContext, type Browser, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { seedPlan } from "../support/plans";

// 063 practice reminders, US3: the personal link of a reminder email turns reminders off with no
// sign-in, and a link that matches nothing gets one neutral page.

// 2026-12-29 is a Tuesday; 19:00 in America/Sao_Paulo (UTC-3) is 22:00 UTC.
const SAVED_AT = "2026-12-29T10:00:00Z";
const DUE_PLUS_5 = "2026-12-29T22:05:00Z";

type Email = { to: string[]; text: string; html: string };

test.use({ timezoneId: "America/Sao_Paulo" });

// The server clock is one global value: the tests of this file take turns with it.
test.describe.configure({ mode: "serial" });

test.afterEach(async ({ request }) => {
  await setClock(request, null);
});

function persona() {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `reminders-off-${id}`, email: `reminders-off-${id}@example.com`, name: "Off Tester" };
}

async function setClock(request: APIRequestContext, now: string | null) {
  const response = await request.post("/__test__/reminders/clock", { data: { now } });
  expect(response.status()).toBe(204);
}

/** Signs in, turns reminders on, fires one due email and returns the path of its turn-off link. */
async function offLinkOf(page: Page, request: APIRequestContext, me: ReturnType<typeof persona>) {
  await signIn(page, me);
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }], { active: true });

  await setClock(request, SAVED_AT);
  await page.goto("/account/reminders");
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#reminders-enabled-on").click();
  await page.locator("#reminders-save").click();
  await expect(page.locator("#reminders-status")).toContainText(/Reminders on|Lembretes ligados/);

  await setClock(request, DUE_PLUS_5);
  expect((await request.post("/__test__/reminders/dispatch")).status()).toBe(200);

  const { emails } = (await (await request.get("/__test__/reminders/mailbox")).json()) as { emails: Email[] };
  const email = emails.find((mail) => mail.to.includes(me.email))!;
  expect(email).toBeDefined();
  const href = email.html.match(/href="([^"]*\/reminders\/off\/[^"]+)"/)![1];
  return new URL(href).pathname;
}

async function freshVisitor(browser: Browser, locale: string) {
  const context = await browser.newContext({ locale, ignoreHTTPSErrors: true });
  return { context, page: await context.newPage() };
}

test.describe("English account", () => {
  test.use({ locale: "en-US" });

  test("US3: the link turns reminders off with no session, and opening it again shows the same page", async ({ page, request, browser }) => {
    const me = persona();
    const path = await offLinkOf(page, request, me);

    const visitor = await freshVisitor(browser, "en-US");
    const response = await visitor.page.goto(path);
    expect(response!.status()).toBe(200);
    expect(response!.headers()["referrer-policy"]).toBe("no-referrer");
    expect(response!.headers()["x-robots-tag"]).toBe("noindex");
    await expect(visitor.page.locator("h1")).toHaveCount(1);
    await expect(visitor.page.locator("#reminders-off-title")).toHaveText("Reminders are off");
    await expect(visitor.page.locator("[role=status] #reminders-off-title")).toBeVisible();
    await expect(visitor.page.locator("#reminders-off-text")).toBeVisible();
    const first = await visitor.page.locator("main").innerText();

    // No sign-in cookie was set and no account data is on the page
    await expect(visitor.page.locator("body")).not.toContainText(me.email);
    await expect(visitor.page.locator("#account-menu-trigger")).toHaveCount(0);

    await visitor.page.goto(path);
    await expect(visitor.page.locator("#reminders-off-title")).toHaveText("Reminders are off");
    expect(await visitor.page.locator("main").innerText()).toBe(first);
    await visitor.context.close();

    await page.goto("/account/reminders");
    await expect(page.locator("#reminders")).toHaveAttribute("data-state", "off");
    await expect(page.locator("#reminders-enabled-off")).toHaveAttribute("aria-pressed", "true");
  });

  test("US3: the same link works for a signed-in visitor", async ({ page, request }) => {
    const path = await offLinkOf(page, request, persona());

    await page.goto(path);
    await expect(page.locator("#reminders-off-title")).toHaveText("Reminders are off");
    await expect(page.locator("h1")).toHaveCount(1);

    await page.locator("#reminders-off-open").click();
    await expect(page).toHaveURL(/\/account\/reminders$/);
    await expect(page.locator("#reminders")).toHaveAttribute("data-state", "off");
  });

  test("US3: a garbled link gets the neutral page and changes nothing", async ({ browser }) => {
    const visitor = await freshVisitor(browser, "en-US");
    for (const token of ["garbled", "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"]) {
      const response = await visitor.page.goto(`/reminders/off/${token}`);
      expect(response!.status()).toBe(200);
      await expect(visitor.page.locator("h1")).toHaveCount(1);
      await expect(visitor.page.locator("#reminders-off-invalid-title")).toHaveText("This link is no longer valid");
      await expect(visitor.page.locator("#reminders-off-invalid-body")).toBeVisible();
      await expect(visitor.page.locator("#reminders-off-sign-in")).toHaveAttribute("href", /\/sign-in/);
      await expect(visitor.page.locator("#reminders-off-title")).toHaveCount(0);
    }
    await visitor.context.close();
  });

  test("US3: the link of a deleted account gets the neutral page", async ({ page, request, browser }) => {
    const path = await offLinkOf(page, request, persona());

    await page.locator("#account-menu-trigger").click();
    await page.locator("#account-delete-link").click();
    await expect(page.locator(".phx-connected")).toBeVisible();
    await page.locator("#account-delete-confirmation").fill("DELETE");
    await page.locator("#account-delete-submit").click();
    await expect(page).toHaveURL(/\/sign-in/);

    const visitor = await freshVisitor(browser, "en-US");
    await visitor.page.goto(path);
    await expect(visitor.page.locator("#reminders-off-invalid-title")).toBeVisible();
    await visitor.context.close();
  });
});

test.describe("Portuguese account", () => {
  test.use({ locale: "pt-BR" });

  test("US3: the confirmation and the neutral page are in Portuguese", async ({ page, request, browser }) => {
    const path = await offLinkOf(page, request, persona());

    const visitor = await freshVisitor(browser, "pt-BR");
    await visitor.page.goto(path);
    await expect(visitor.page.locator("html")).toHaveAttribute("lang", "pt-BR");
    await expect(visitor.page.locator("#reminders-off-title")).toHaveText("Os lembretes estão desligados");

    await visitor.page.goto("/reminders/off/garbled");
    await expect(visitor.page.locator("#reminders-off-invalid-title")).toHaveText("Este link não é mais válido");
    await visitor.context.close();
  });
});
