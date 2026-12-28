import { test, expect } from "@playwright/test";
import { dismissWelcome, fillConsent, signIn } from "../support/auth";
import {
  deleteAllPlans,
  loadStarterPlans,
  makeSignedInOnly,
  openGallery,
  publishPlan,
  teamWithdraw,
  withdrawPublication,
} from "../support/gallery";
import { expectNoPageHScroll } from "../support/layout";
import { seedPlan } from "../support/plans";
import { mintTeamToken } from "../support/templates";

// 059 US1: with no session, a visitor reads an available team plan, a public community plan and
// an exercise of each, with no sign-in screen on the way. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function expectConnected(page: import("@playwright/test").Page) {
  await expect(page.locator(".phx-connected").first()).toBeVisible();
}

test("a visitor reads a team plan and an exercise, and goes back to the plan", async ({ page }) => {
  await page.goto("/gallery/plans/pentatonic-starter");
  await expectConnected(page);

  await expect(page).toHaveURL(/\/gallery\/plans\/pentatonic-starter$/);
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await expect(page.locator("#gallery-week > li")).toHaveCount(7);
  await expect(page.locator("#visitor-sign-in")).toBeVisible();
  await expect(page.locator("#account-menu, #gallery-copy, #gallery-report-button")).toHaveCount(0);

  await page.locator("#gallery-block-1-1-open").click();
  await expect(page).toHaveURL(/\/gallery\/plans\/pentatonic-starter\/exercises\/[^/?]+$/);
  await expect(page.locator("#gallery-exercise-name")).toBeVisible();
  await expect(page.locator("#visitor-sign-in")).toBeVisible();

  await page.locator("#gallery-exercise-back").click();
  await expect(page).toHaveURL(/\/gallery\/plans\/pentatonic-starter$/);
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
});

test("a visitor reads a public publication with its author's name, and an exercise", async ({ browser, page }) => {
  const title = `Open week ${Date.now()}`;
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;

  const authorContext = await browser.newContext({ locale: "en-US" });
  const author = await authorContext.newPage();
  await signIn(author, { sub: `visitor-read-${id}`, email: `visitor-read-${id}@example.com`, name: "Ana Souza" });
  const planId = await seedPlan(author, [
    { day: 1, count: 2, duration_minutes: 20 },
    { day: 4, count: 1, duration_minutes: 30 },
  ]);
  await publishPlan(author, planId, { title });
  await openGallery(author, `?source=community&q=${encodeURIComponent(title)}`);
  await author.locator("#gallery_plans > li a").click();
  await expect(author.locator("#gallery-plan-title")).toHaveText(title);
  const publicationUrl = new URL(author.url()).pathname;

  await page.goto(publicationUrl);
  await expectConnected(page);
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator("#gallery-plan-totals")).toContainText("Ana Souza");
  await expect(page.locator("#gallery-plan")).not.toContainText(`visitor-read-${id}@example.com`);
  await expect(page.locator("#visitor-sign-in")).toBeVisible();
  await expect(page.locator("#gallery-copy, #gallery-report-button, #report-panel")).toHaveCount(0);

  await page.locator("#gallery-plan a[href*='/exercises/']").first().click();
  await expect(page.locator("#gallery-exercise-name")).toBeVisible();
  await expect(page).toHaveURL(/\/gallery\/publications\/[^/]+\/exercises\/[^/?]+$/);
  await expect(page.locator("#visitor-sign-in")).toBeVisible();

  await authorContext.close();
});

for (const width of [320, 1440]) {
  test(`the visitor plan page does not overflow sideways at ${width}`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await page.goto("/gallery/plans/pentatonic-starter");
    await expect(page.locator("#gallery-plan-title")).toBeVisible();
    await expectNoPageHScroll(page);

    await page.goto("/gallery/plans/pentatonic-starter/exercises/chromatic-1-2-3-4");
    await expect(page.locator("#gallery-exercise-name")).toBeVisible();
    await expectNoPageHScroll(page);
  });
}

// 059 US4: a plan that is not public does not leak, and a withdrawn plan disappears at once.
function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `visitor-${label}-${id}`, email: `visitor-${label}-${id}@example.com`, name };
}

async function publishAs(page: import("@playwright/test").Page, title: string, name: string) {
  await signIn(page, persona("author", name));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: `Plan ${title}` });
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  return { planId, href };
}

test("a signed-in-only publication asks a visitor to sign in and shows the plan after sign-in", async ({
  browser,
  page,
}) => {
  const title = `Quiet week ${Date.now()}`;
  const authorContext = await browser.newContext({ locale: "en-US" });
  const author = await authorContext.newPage();
  const { planId, href } = await publishAs(author, title, "Ana Souza");
  await makeSignedInOnly(author, planId);

  const response = await page.goto(href);
  expect(response?.status()).toBe(200);
  expect(response?.headers()["x-robots-tag"]).toBe("noindex");
  await expect(page.locator("#plan-sign-in-required")).toBeVisible();
  await expect(page.locator("#gallery-plan")).toHaveCount(0);
  await expect(page.locator("body")).not.toContainText(title);
  expect(await page.content()).not.toContain(title);

  await page.locator("#plan-sign-in-required-action").click();
  await expect(page).toHaveURL(/\/sign-in\?return_to=/);
  const [popup] = await Promise.all([page.waitForEvent("popup"), page.locator("#google-sign-in").click()]);
  await expect(popup.locator("#simulated-google-form")).toBeVisible();
  await fillConsent(popup, persona("reader", "Bruno Lima"));
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(new RegExp(`${href}$`));
  await dismissWelcome(page);
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);

  await authorContext.close();
});

test("a withdrawn plan is not available for a visitor and for a signed-in user at once", async ({
  browser,
  page,
  request,
}) => {
  const title = `Withdrawn week ${Date.now()}`;
  const authorContext = await browser.newContext({ locale: "en-US" });
  const author = await authorContext.newPage();
  const token = await mintTeamToken(request, "Ana (visitor read)");
  const { planId, href } = await publishAs(author, title, "Ana Souza");

  await page.goto(href);
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);

  await withdrawPublication(author, planId);

  const reload = await page.goto(href);
  expect(reload?.status()).toBe(404);
  expect(reload?.headers()["x-robots-tag"]).toBe("noindex");
  await expect(page.locator("#gallery-unavailable")).toBeVisible();
  await expect(page.locator("body")).not.toContainText(title);

  const member = await author.goto(href);
  expect(member?.status()).toBe(404);
  await expect(author.locator("#gallery-unavailable")).toBeVisible();

  // Team withdrawal answers the same way, and a copy kept by the browser is not served: going
  // back to the address asks the server again.
  const second = `Team withdrawn ${Date.now()}`;
  const secondContext = await browser.newContext({ locale: "en-US" });
  const other = await publishAs(await secondContext.newPage(), second, "Ana Souza");
  await page.goto(other.href);
  await expect(page.locator("#gallery-plan-title")).toHaveText(second);
  await page.goto("/gallery");
  await teamWithdraw(request, token, other.href.split("/gallery/publications/")[1]);
  await page.goBack();
  await expect(page.locator("#gallery-unavailable")).toBeVisible();

  await secondContext.close();
  await authorContext.close();
});

// 059 US6: a client address that opened too many plan pages gets the "too many requests" page and
// nothing of the plan. The e2e server never limits 127.0.0.1 in practice, so each case gives
// the browser its own documentation address (`x-e2e-client-ip`, read because the e2e server sets
// CLIENT_IP_HEADER) and fills that address's window through the test-only route; the 61st real
// opening is covered by ExUnit.
async function exhaust(request: import("@playwright/test").APIRequestContext, address: string) {
  const response = await request.post("/__test__/public-plan-limiter/exhaust", { data: { address } });
  expect(response.status()).toBe(204);
}

for (const [locale, address, heading] of [
  ["en-US", "203.0.113.41", "Too many requests"],
  ["pt-BR", "203.0.113.42", "Muitas requisições"],
] as const) {
  test(`a limited address sees the too-many-requests page (${locale})`, async ({ browser, request }) => {
    await exhaust(request, address);

    const context = await browser.newContext({ locale, extraHTTPHeaders: { "x-e2e-client-ip": address } });
    const page = await context.newPage();

    const response = await page.goto("/gallery/plans/pentatonic-starter");
    expect(response?.status()).toBe(429);
    expect(Number(response?.headers()["retry-after"])).toBeGreaterThan(0);
    expect(response?.headers()["x-robots-tag"]).toBe("noindex");
    await expect(page.locator("#plan-rate-limited")).toBeVisible();
    await expect(page.locator("#plan-rate-limited h1")).toHaveText(heading);
    await expect(page.locator("#gallery-plan, #gallery-plan-title, #gallery-week")).toHaveCount(0);

    // Another address reads at the same time.
    const other = await browser.newContext({ locale, extraHTTPHeaders: { "x-e2e-client-ip": "203.0.113.99" } });
    const otherPage = await other.newPage();
    const ok = await otherPage.goto("/gallery/plans/pentatonic-starter");
    expect(ok?.status()).toBe(200);
    await expect(otherPage.locator("#gallery-plan-title")).toBeVisible();

    await other.close();
    await context.close();
  });
}
