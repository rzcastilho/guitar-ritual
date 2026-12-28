import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import {
  deleteAllPlans,
  loadStarterPlans,
  makeSignedInOnly,
  openGallery,
  publishPlan,
  seedManyPlans,
  withdrawPublication,
} from "../support/gallery";
import { seedPlan } from "../support/plans";

// 060 US1: with no session, a visitor browses and filters the gallery list. Gallery data is global,
// so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("a visitor opens the list with no sign-in screen and filters it", async ({ page }) => {
  await openGallery(page);

  await expect(page).toHaveURL(/\/gallery$/);
  await expect(page.locator("#visitor-sign-in")).toBeVisible();
  await expect(page.locator("#gallery-filters")).toBeVisible();
  const cards = page.locator("#gallery_plans > li");
  await expect(cards).toHaveCount(6);
  await expect(page.locator("#gallery-count")).toContainText("6");
  await expect(page.locator("#account-menu, [data-own]")).toHaveCount(0);

  await page.locator("label:has(#gallery-level-beginner)").click();
  await expect(page).toHaveURL(/level=beginner/);
  await expect(cards).toHaveCount(2);
  await page.locator("label:has(#gallery-topic-scales)").click();
  await expect(page).toHaveURL(/topic=scales/);
  await expect(cards).toHaveCount(1);
  await expect(page.locator("#gallery-plan-link-pentatonic-starter")).toBeVisible();
  await expect(page.locator("#gallery-count")).toContainText("1");
});

test("the same address in another session shows the same cards", async ({ page, browser }) => {
  await openGallery(page, "?level=beginner&topic=scales");
  await expect(page.locator("#gallery_plans > li")).toHaveCount(1);

  const other = await browser.newContext({ locale: "en-US" });
  const second = await other.newPage();
  await openGallery(second, "?level=beginner&topic=scales");
  await expect(second.locator("#gallery_plans > li")).toHaveCount(1);
  await expect(second.locator("#gallery-plan-link-pentatonic-starter")).toBeVisible();
  await expect(second.locator("#gallery-count")).toHaveText(await page.locator("#gallery-count").innerText());
  await other.close();
});

test("Back restores the previous filters", async ({ page }) => {
  await openGallery(page);
  const cards = page.locator("#gallery_plans > li");

  await page.locator("label:has(#gallery-level-beginner)").click();
  await expect(page).toHaveURL(/level=beginner/);
  await expect(cards).toHaveCount(2);
  await page.locator("label:has(#gallery-topic-scales)").click();
  await expect(page).toHaveURL(/topic=scales/);
  await expect(cards).toHaveCount(1);

  await page.goBack();
  await expect(page).toHaveURL(/level=beginner/);
  await expect(page).not.toHaveURL(/topic=/);
  await expect(page.locator("#gallery-level-beginner")).toBeChecked();
  await expect(cards).toHaveCount(2);

  await page.goBack();
  await expect(page).toHaveURL(/\/gallery$/);
  await expect(cards).toHaveCount(6);
});

test("a card opens a readable plan with a way back to the same filtered list", async ({ page }) => {
  await openGallery(page, "?level=beginner&topic=scales");

  await page.locator("#gallery-plan-link-pentatonic-starter").click();
  await expect(page).toHaveURL(/\/gallery\/plans\/pentatonic-starter\?.*level=beginner/);
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await expect(page.locator("#visitor-sign-in")).toBeVisible();

  await page.locator("#gallery-back").click();
  await expect(page).toHaveURL(/\/gallery\?.*level=beginner/);
  await expect(page).toHaveURL(/topic=scales/);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(1);
});

test("a full page of 20 cards grows with show more", async ({ page, request }) => {
  await seedManyPlans(request, 25);
  await openGallery(page);

  const cards = page.locator("#gallery_plans > li");
  await expect(cards).toHaveCount(20);
  await page.locator("#gallery-show-more").click();
  await expect(cards).toHaveCount(31);
  await expect(page.locator("#gallery-show-more")).toHaveCount(0);
});

// 060 US2: a publication the visitor may not read never shows; the empty states are honest.
async function author(page: Page, label: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await signIn(page, { sub: `visitor-list-${label}-${id}`, email: `visitor-list-${label}-${id}@example.com`, name: "List Author" });
  return seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }]);
}

test("a signed-in-only publication is hidden from a visitor and shown to a signed-in reader", async ({ page, browser }) => {
  const word = `quimera${Date.now()}`;
  const planId = await author(page, "reach");
  await publishPlan(page, planId, { title: `Plan ${word}`, description: `About ${word}` });
  await makeSignedInOnly(page, planId);

  const visitorContext = await browser.newContext({ locale: "en-US" });
  const visitor = await visitorContext.newPage();
  await openGallery(visitor);
  await expect(visitor.locator("#gallery_plans > li")).toHaveCount(6);
  await expect(visitor.locator("#gallery-count")).toContainText("6");
  await openGallery(visitor, `?q=${word}`);
  await expect(visitor.locator("#gallery-no-results")).toBeVisible();
  await expect(visitor.locator("#gallery_plans > li")).toHaveCount(0);

  await openGallery(page, `?q=${word}`);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(1);
  await expect(page.locator("#gallery-count")).toContainText("1");
  await visitorContext.close();
});

test("making a publication public lists it on the next load and withdrawing removes it", async ({ page, browser }) => {
  const word = `fresca${Date.now()}`;
  const planId = await author(page, "fresh");
  await publishPlan(page, planId, { title: `Plan ${word}`, description: `About ${word}` });
  await makeSignedInOnly(page, planId);

  const visitorContext = await browser.newContext({ locale: "en-US" });
  const visitor = await visitorContext.newPage();
  await openGallery(visitor, `?q=${word}`);
  await expect(visitor.locator("#gallery-no-results")).toBeVisible();

  await page.goto(`/plan/${planId}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#publication-make-public").click();
  await page.locator("#publication-make-public-confirm").click();
  await expect(page.locator("#publication-reach")).toContainText("Public");

  await openGallery(visitor, `?q=${word}`);
  await expect(visitor.locator("#gallery_plans > li")).toHaveCount(1);

  await withdrawPublication(page, planId);
  await openGallery(visitor, `?q=${word}`);
  await expect(visitor.locator("#gallery-no-results")).toBeVisible();
  await expect(visitor.locator("#gallery_plans > li")).toHaveCount(0);
  await visitorContext.close();
});

test("a search with no match shows the no-results panel and clearing returns the list", async ({ page }) => {
  await openGallery(page, "?q=nadaquecombine");
  await expect(page.locator("#gallery-no-results")).toBeVisible();
  await expect(page.locator("#gallery-count")).toContainText("0");
  await expect(page.locator("#gallery_plans > li")).toHaveCount(0);

  await page.locator("#gallery-clear-filters").click();
  await expect(page).toHaveURL(/\/gallery$/);
  await expect(page.locator("#gallery-no-results")).toHaveCount(0);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(6);
});

test("with no public plan at all the visitor sees the empty state without count or clear action", async ({ page, request }) => {
  await deleteAllPlans(request);
  await openGallery(page);
  await expect(page.locator("#gallery-empty")).toBeVisible();
  await expect(page.locator("#gallery-count")).toHaveCount(0);
  await expect(page.locator("#gallery-clear-filters")).toHaveCount(0);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(0);
});

// 060 US5: interface and team text follow the browser language; the address and the filters do not.
test("the list reads in the language of the browser, with the same address and filters", async ({ browser }) => {
  const address = "?level=beginner&topic=scales";
  const pt = await browser.newContext({ locale: "pt-BR" });
  const en = await browser.newContext({ locale: "en-US" });
  const ptPage = await pt.newPage();
  const enPage = await en.newPage();

  await openGallery(ptPage, address);
  await openGallery(enPage, address);

  await expect(ptPage).toHaveURL(/\/gallery\?level=beginner&topic=scales$/);
  await expect(enPage).toHaveURL(/\/gallery\?level=beginner&topic=scales$/);
  await expect(ptPage.locator("#gallery-heading")).toHaveText("Galeria");
  await expect(enPage.locator("#gallery-heading")).toHaveText("Gallery");

  await expect(ptPage.locator("#gallery_plans [data-role=title]")).toHaveText("Pentatônica para iniciantes");
  await expect(enPage.locator("#gallery_plans [data-role=title]")).toHaveText("Pentatonic for beginners");
  await expect(ptPage.locator("#gallery_plans > li")).toHaveCount(1);
  await expect(enPage.locator("#gallery_plans > li")).toHaveCount(1);
  await expect(ptPage.locator("#gallery-level-beginner")).toBeChecked();
  await expect(enPage.locator("#gallery-level-beginner")).toBeChecked();
  await expect(ptPage.locator("#gallery-topic-scales")).toBeChecked();
  await expect(enPage.locator("#gallery-topic-scales")).toBeChecked();

  // The search matches the text shown in that language.
  await openGallery(enPage, "?q=Pentatonic+for+beginners");
  await expect(enPage.locator("#gallery_plans [data-role=title]")).toHaveText("Pentatonic for beginners");
  await openGallery(enPage, "?q=Pentat%C3%B4nica+para+iniciantes");
  await expect(enPage.locator("#gallery-no-results")).toBeVisible();
  await openGallery(ptPage, "?q=Pentat%C3%B4nica+para+iniciantes");
  await expect(ptPage.locator("#gallery_plans [data-role=title]")).toHaveText("Pentatônica para iniciantes");
  await openGallery(ptPage, "?q=Pentatonic+for+beginners");
  await expect(ptPage.locator("#gallery-no-results")).toBeVisible();

  await pt.close();
  await en.close();
});

// 060 US6: one address opening the list too often is slowed; filters and "show more" inside an open
// list are never counted. The e2e server never limits 127.0.0.1 in practice (a high limit), so the
// refusal case gives the browser its own documentation address (`x-e2e-client-ip`, read because
// the e2e server sets CLIENT_IP_HEADER) and fills that address's list window through the
// test-only route; the 61st real opening is covered by ExUnit.
async function exhaustList(request: import("@playwright/test").APIRequestContext, address: string) {
  const response = await request.post("/__test__/public-plan-limiter/exhaust", {
    data: { address, bucket: "gallery_list" },
  });
  expect(response.status()).toBe(204);
}

test("an address that opened the list too often is refused, and plan pages still read", async ({ browser, request }) => {
  const address = "203.0.113.61";
  await exhaustList(request, address);

  const context = await browser.newContext({ locale: "en-US", extraHTTPHeaders: { "x-e2e-client-ip": address } });
  const page = await context.newPage();

  const response = await page.goto("/gallery");
  expect(response?.status()).toBe(429);
  expect(Number(response?.headers()["retry-after"])).toBeGreaterThan(0);
  expect(response?.headers()["x-robots-tag"]).toBe("noindex");
  await expect(page.locator("#plan-rate-limited h1")).toHaveText("Too many requests");
  await expect(page.locator("#gallery_plans, #gallery-filters")).toHaveCount(0);

  const plan = await page.goto("/gallery/plans/pentatonic-starter");
  expect(plan?.status()).toBe(200);
  await expect(page.locator("#gallery-plan")).toBeVisible();
  await context.close();

  const other = await browser.newContext({ locale: "en-US", extraHTTPHeaders: { "x-e2e-client-ip": "203.0.113.62" } });
  const otherPage = await other.newPage();
  await openGallery(otherPage);
  await expect(otherPage.locator("#gallery_plans > li")).toHaveCount(6);
  await other.close();
});

test("100 filter changes in one open list are never refused", async ({ page }) => {
  await openGallery(page);
  const cards = page.locator("#gallery_plans > li");

  for (let i = 0; i < 50; i++) {
    await page.locator("label:has(#gallery-level-intermediate)").click();
    await page.locator("label:has(#gallery-level-beginner)").click();
  }

  await expect(page).toHaveURL(/level=beginner/);
  await expect(cards).toHaveCount(2);
  await expect(page.locator("#plan-rate-limited")).toHaveCount(0);
  await expect(page.locator("#gallery-filters")).toBeVisible();
});

test("a human flow of open, show more, filter and open a plan is never refused", async ({ page, request }) => {
  await seedManyPlans(request, 25);
  await openGallery(page);

  await page.locator("#gallery-show-more").click();
  await expect(page.locator("#gallery_plans > li")).toHaveCount(31);
  await page.locator("label:has(#gallery-level-beginner)").click();
  await expect(page).toHaveURL(/level=beginner/);
  await page.locator("label:has(#gallery-topic-scales)").click();
  await expect(page.locator("#gallery-plan-link-pentatonic-starter")).toBeVisible();

  await page.locator("#gallery-plan-link-pentatonic-starter").click();
  await expect(page.locator("#gallery-plan")).toBeVisible();
  await page.goBack();
  await expect(page.locator("#gallery-heading")).toBeVisible();
  await expect(page.locator("#plan-rate-limited")).toHaveCount(0);
  await expect(page.locator("#gallery-plan-link-pentatonic-starter")).toBeVisible();
});
