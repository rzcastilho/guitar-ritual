import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import {
  deleteAllPlans,
  loadStarterPlans,
  openGallery,
  publishPlan,
  sendReport,
} from "../support/gallery";
import { seedPlan } from "../support/plans";

// 039 US3: no repeat reports, a per-user limit, no report on own or team plans, sign-in required.
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `report-limits-${label}-${id}`, email: `report-limits-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("a second report of the same plan is blocked and the plan shows as sent", async ({ browser, page }) => {
  const title = `Once only ${Date.now()}`;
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
  const url = page.url();

  await sendReport(page, { reason: "copyright" });
  await expect(page.locator("#report-received")).toBeVisible();

  await page.goto(url);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#gallery-report-sent")).toBeVisible();
  await expect(page.locator("#gallery-report-button")).toHaveCount(0);

  await authorContext.close();
});

test("the 11th report in 24 hours is refused with the form kept; it works once the window passes", async ({
  browser,
  page,
  request,
}) => {
  const reporter = persona("r", "Rita Reporter");
  // Publishing is limited to 5 per author per day (037), so a new author takes each batch of 5.
  const authorContexts = [];
  for (let i = 0; i < 11; i++) {
    if (i % 5 === 0) {
      authorContexts.push(await browser.newContext({ locale: "en-US" }));
      await signIn(await authorContexts[authorContexts.length - 1].newPage(), persona(`a${i}`, "Ana Souza"));
    }
    const author = authorContexts[authorContexts.length - 1].pages()[0];
    const planId = await seedPlan(author, [{ day: 1, count: 2, duration_minutes: 20 }]);
    await publishPlan(author, planId, { title: `Limit plan ${i} ${Date.now()}` });
  }

  await signIn(page, reporter);
  await openGallery(page, "?source=community");
  const hrefs = await page
    .locator("#gallery_plans > li a")
    .evaluateAll(links => links.map(l => l.getAttribute("href") as string));
  expect(hrefs.length).toBeGreaterThanOrEqual(11);

  for (const href of hrefs.slice(0, 10)) {
    await page.goto(href);
    await expect(page.locator(".phx-connected").first()).toBeVisible();
    await sendReport(page, { reason: "other", comment: "limit test" });
    await expect(page.locator("#report-received")).toBeVisible();
  }

  await page.goto(hrefs[10]);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await sendReport(page, { reason: "copyright", comment: "kept text" });
  await expect(page.locator("#report-form-error")).toBeVisible();
  await expect(page.locator("#report-panel")).toBeVisible();
  await expect(page.locator("#report-comment")).toHaveValue("kept text");
  await expect(page.locator("#report-reason-copyright")).toBeChecked();

  // The window passes: the same report now goes through.
  const aged = await request.post("/__test__/reports/age", {
    data: { email: reporter.email, seconds: 86_500 },
  });
  expect(aged.status()).toBe(204);

  await page.locator("#report-send").click();
  await expect(page.locator("#report-received")).toBeVisible();

  for (const context of authorContexts) await context.close();
});

test("no report control on own or team plans", async ({ page }) => {
  const title = `Mine ${Date.now()}`;
  await signIn(page, persona("o", "Olga Owner"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }]);
  await publishPlan(page, planId, { title });

  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await page.locator("#gallery_plans > li a").click();
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#gallery-report-button")).toHaveCount(0);

  await page.goto("/gallery/plans/pentatonic-starter");
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await expect(page.locator("#gallery-report-button")).toHaveCount(0);
});

test("a signed-out visitor sees an unknown publication as not available, with no report control", async ({ page }) => {
  await page.goto("/gallery/publications/00000000-0000-0000-0000-000000000000");
  await expect(page).toHaveURL(/\/gallery\/publications\//);
  await expect(page.locator("#gallery-unavailable")).toBeVisible();
  await expect(page.locator("#gallery-report-button")).toHaveCount(0);
});
