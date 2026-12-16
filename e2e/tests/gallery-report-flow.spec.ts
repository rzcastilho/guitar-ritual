import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 039 US1: another user reports a published plan from its gallery detail; the plan stays listed
// and the author sees nothing. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `report-flow-${label}-${id}`, email: `report-flow-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("a reader reports a plan: confirmation, sent tag after reload, plan still listed, author unaware", async ({
  browser,
  page,
}) => {
  const title = `Reported week ${Date.now()}`;

  const authorContext = await browser.newContext({ locale: "en-US" });
  const author = await authorContext.newPage();
  await signIn(author, persona("a", "Ana Souza"));
  const planId = await seedPlan(author, [{ day: 1, count: 2, duration_minutes: 20 }]);
  await publishPlan(author, planId, { title });

  await signIn(page, persona("b", "Bruno Lima"));
  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await page.locator("#gallery_plans > li a").click();
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  const publicationUrl = page.url();

  await page.locator("#gallery-report-button").click();
  await expect(page.locator("#report-panel")).toBeVisible();
  await expect(page.locator("#report-panel-heading")).toBeFocused();
  await expect(page.locator("#report-comment-remaining")).toContainText("1000 characters left");

  await page.locator("#report-comment").fill("Not suitable for the gallery");
  await expect(page.locator("#report-comment-remaining")).toContainText("972 characters left");

  // No reason: refused, the typed comment stays.
  await page.locator("#report-send").click();
  await expect(page.locator("#report-reason-error")).toBeVisible();
  await expect(page.locator("#report-comment")).toHaveValue("Not suitable for the gallery");

  await page.locator("label.chip:has(#report-reason-copyright)").click();
  await page.locator("#report-send").click();
  await expect(page.locator("#report-received")).toBeVisible();
  await expect(page.locator("#report-panel")).toHaveCount(0);
  await expect(page.locator("#gallery-report-sent")).toBeVisible();

  await page.reload();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#gallery-report-sent")).toBeVisible();
  await expect(page.locator("#gallery-report-button")).toHaveCount(0);

  // The plan is still listed in the gallery search.
  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(1);

  // The author's own page is unchanged: no report control, no indicator.
  await openGallery(author, `?source=community&q=${encodeURIComponent(title)}`);
  await author.locator("#gallery_plans > li a").click();
  await expect(author.locator("#gallery-plan-title")).toHaveText(title);
  await expect(author.locator("#gallery-report-button")).toHaveCount(0);
  await expect(author.locator("#gallery-report-sent")).toHaveCount(0);
  await expect(author.locator("#report-received")).toHaveCount(0);

  await authorContext.close();
  expect(publicationUrl).toContain("/gallery/publications/");
});
