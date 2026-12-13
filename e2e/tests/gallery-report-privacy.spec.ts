import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan, sendReport } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 039 privacy: the author never learns that a plan was reported, by whom, or how often, on any
// screen they can reach. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `report-privacy-${label}-${id}`, email: `report-privacy-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function expectNoTrace(page: Page, reporterName: string, comment: string) {
  const body = (await page.locator("body").innerText()).toLowerCase();
  expect(body).not.toContain(reporterName.toLowerCase());
  expect(body).not.toContain(comment.toLowerCase());
  await expect(page.locator("#gallery-report-button, #gallery-report-sent, #report-received, #report-panel")).toHaveCount(0);
}

test("the author sees no sign of the reports on any screen they can reach", async ({ browser, page }) => {
  const title = `Private reports ${Date.now()}`;
  const reporters = [persona("r1", "Zelda Quarterman"), persona("r2", "Yara Whitlock")];
  const comment = "Secret complaint text";

  await signIn(page, persona("a", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }]);
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  const publicationPath = href.slice(href.indexOf("/gallery/publications/"));

  // Two different readers report the same publication.
  for (const reporter of reporters) {
    const context = await browser.newContext({ locale: "en-US" });
    const reader = await context.newPage();
    await signIn(reader, reporter);
    await reader.goto(publicationPath);
    await expect(reader.locator(".phx-connected").first()).toBeVisible();
    await sendReport(reader, { reason: "other", comment });
    await expect(reader.locator("#report-received")).toBeVisible();
    await context.close();
  }

  // The author's screens: the gallery detail, the plan, the plans list, the gallery listing.
  for (const path of [publicationPath, `/plan/${planId}`, "/plans"]) {
    await page.goto(path);
    await expect(page.locator(".phx-connected").first()).toBeVisible();
    for (const reporter of reporters) await expectNoTrace(page, reporter.name, comment);
  }

  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(1);
  for (const reporter of reporters) await expectNoTrace(page, reporter.name, comment);
  await page.locator("#gallery_plans > li a").click();
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  for (const reporter of reporters) await expectNoTrace(page, reporter.name, comment);
});
