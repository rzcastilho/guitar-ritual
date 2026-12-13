import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan, withdrawPublication } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 039 US4: the publication is withdrawn while the report panel is open; sending is refused.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `report-gone-${label}-${id}`, email: `report-gone-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("a report on a publication withdrawn meanwhile shows the unavailable state", async ({ browser, page }) => {
  const title = `Vanishing week ${Date.now()}`;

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

  await page.locator("#gallery-report-button").click();
  await expect(page.locator("#report-panel")).toBeVisible();
  await page.locator("label.chip:has(#report-reason-other)").click();

  await withdrawPublication(author, planId);

  await page.locator("#report-send").click();
  await expect(page.locator("#gallery-unavailable")).toBeVisible();
  await expect(page.locator("#report-panel")).toHaveCount(0);
  await expect(page.locator("#report-received")).toHaveCount(0);

  await authorContext.close();
});
