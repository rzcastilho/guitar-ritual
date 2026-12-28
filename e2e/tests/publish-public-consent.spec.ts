import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, makeSignedInOnly, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 059 US3: the author is told, before confirming, that anyone on the internet can read the plan
// and the display name; an older publication stays signed-in only until the author acts, and
// there is no way back except withdrawing. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function author(page: Page, label: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await signIn(page, { sub: `consent-${label}-${id}`, email: `consent-${label}-${id}@example.com`, name: "Consent Author" });
  return seedPlan(page, [{ day: 2, count: 1, duration_minutes: 20 }]);
}

async function connected(page: Page) {
  await expect(page.locator(".phx-connected").first()).toBeVisible();
}

/** Opens the publication address as a visitor (the `page` fixture has no session). */
async function expectVisitorReads(visitor: Page, href: string, title: string) {
  await visitor.goto(href);
  await connected(visitor);
  await expect(visitor.locator("#gallery-plan-title")).toHaveText(title);
}

async function expectVisitorMustSignIn(visitor: Page, href: string) {
  await visitor.goto(href);
  await expect(visitor.locator("#plan-sign-in-required, #google-sign-in").first()).toBeVisible();
  await expect(visitor.locator("#gallery-plan-title")).toHaveCount(0);
}

test("publishing shows the public notice before confirming and repeats it afterwards", async ({ page, browser }) => {
  const title = `Consent ${Date.now()}`;
  const planId = await author(page, "publish");

  await page.goto(`/plan/${planId}/publish`);
  await connected(page);
  await page.locator("#publish-title").fill(title);
  await page.locator("#publish-description").fill(`About ${title}`);
  await page.locator("label.chip:has(#publish-level-beginner)").click();
  await page.locator("label.chip:has(#publish-topic-technique)").click();
  await page.locator("#publish-continue").click();

  await expect(page.locator("#publish-preview")).toBeVisible();
  await expect(page.locator("#publish-public-notice")).toContainText("Anyone on the internet");
  await expect(page.locator("#publish-update-makes-public")).toHaveCount(0);
  await page.locator("#publish-confirm").click();

  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#publish-success-public")).toContainText("anyone on the internet");
  await expect(page.locator("#publication-reach")).toContainText("Public");
  await expect(page.locator("#publication-make-public")).toHaveCount(0);

  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  const visitorContext = await browser.newContext({ locale: "en-US" });
  await expectVisitorReads(await visitorContext.newPage(), href, title);
  await visitorContext.close();
});

test("an older publication is signed-in only until the author makes it public, and cancel changes nothing", async ({
  page,
  browser,
}) => {
  const title = `Older ${Date.now()}`;
  const planId = await author(page, "older");
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  await makeSignedInOnly(page, planId);

  const visitorContext = await browser.newContext({ locale: "en-US" });
  const visitor = await visitorContext.newPage();
  await expectVisitorMustSignIn(visitor, href);

  await page.goto(`/plan/${planId}`);
  await connected(page);
  await expect(page.locator("#publication-reach")).toContainText("signed-in users only");
  await page.locator("#publication-make-public").click();
  await expect(page.locator("#publication-make-public-confirmation")).toBeVisible();
  await expect(page.locator("#publication-make-public-body")).toContainText("Anyone on the internet");

  await page.locator("#publication-make-public-cancel").click();
  await expect(page.locator("#publication-make-public-confirmation")).toHaveCount(0);
  await expect(page.locator("#publication-make-public")).toBeVisible();
  await expectVisitorMustSignIn(visitor, href);

  await page.locator("#publication-make-public").click();
  await page.locator("#publication-make-public-confirm").click();
  await expect(page.locator("#publication-reach")).toContainText("Public");
  await expect(page.locator("#publication-make-public")).toHaveCount(0);
  await expect(page.locator("#publish-success-public")).toBeVisible();

  await expectVisitorReads(visitor, href, title);
  await visitorContext.close();
});

test("updating a signed-in publication says it also makes the plan public, and confirming does", async ({
  page,
  browser,
}) => {
  const title = `Update ${Date.now()}`;
  const planId = await author(page, "update");
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  await makeSignedInOnly(page, planId);

  await page.goto(`/plan/${planId}/publish/update`);
  await connected(page);
  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-preview")).toBeVisible();
  await expect(page.locator("#publish-public-notice")).toBeVisible();
  await expect(page.locator("#publish-update-makes-public")).toBeVisible();

  // Backing out applies neither the update nor the widening.
  await page.locator("#publish-back").click();
  await page.goto(`/plan/${planId}`);
  await expect(page.locator("#publication-reach")).toContainText("signed-in users only");

  await page.goto(`/plan/${planId}/publish/update`);
  await connected(page);
  await page.locator("#publish-continue").click();
  await page.locator("#publish-confirm").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#publication-reach")).toContainText("Public");

  const visitorContext = await browser.newContext({ locale: "en-US" });
  await expectVisitorReads(await visitorContext.newPage(), href, title);
  await visitorContext.close();
});

test("there is no way to narrow a public publication; withdrawing ends its reach", async ({ page, browser }) => {
  const title = `Withdraw ${Date.now()}`;
  const planId = await author(page, "withdraw");
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";

  await expect(page.locator("#publication-reach")).toContainText("Public");
  await expect(page.locator("#publication-make-public")).toHaveCount(0);
  await expect(page.locator("#plan-withdraw")).toBeVisible();

  const visitorContext = await browser.newContext({ locale: "en-US" });
  const visitor = await visitorContext.newPage();
  await expectVisitorReads(visitor, href, title);

  await page.locator("#plan-withdraw").click();
  await page.locator("#plan-withdraw-confirm").click();
  await expect(page.locator("#plan-published")).toHaveCount(0);

  await visitor.goto(href);
  await expect(visitor.getByRole("heading", { level: 1, name: "This plan is no longer available" })).toBeVisible();
  await expect(visitor.locator("#gallery-plan-title")).toHaveCount(0);
  await visitorContext.close();
});
