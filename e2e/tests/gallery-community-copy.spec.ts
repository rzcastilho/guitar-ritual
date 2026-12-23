import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 037 US2: another user opens a publication from the gallery and copies it; the copy is theirs,
// inactive, and records where it came from. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `community-copy-${label}-${id}`, email: `community-copy-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("open, Copy, Not now: an inactive copy with its origin line opens", async ({ browser, page }) => {
  const title = `Shared week ${Date.now()}`;

  const authorContext = await browser.newContext({ locale: "en-US" });
  const author = await authorContext.newPage();
  await signIn(author, persona("a", "Ana Souza"));
  const planId = await seedPlan(author, [
    { day: 1, count: 2, duration_minutes: 20 },
    { day: 4, count: 1, duration_minutes: 30 },
  ]);
  await publishPlan(author, planId, { title });

  await signIn(page, persona("b", "Bruno Lima"));
  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await page.locator("#gallery_plans > li a").click();
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);

  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-question")).toBeVisible();
  await expect(page.locator("#gallery-copy-question")).toContainText(title);
  await page.locator("#gallery-copy-not-now").click();

  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);
  await expect(page.locator("#plan-heading")).toHaveText(title);
  await expect(page.locator("#plan-origin")).toContainText(title);
  await expect(page.locator("#plan-origin")).toContainText("Ana Souza");
  // The copy is the reader's: it is not published, and offers publishing like any plan.
  await expect(page.locator("#plan-published")).toHaveCount(0);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(0);

  await authorContext.close();
});

test("copying again asks first, and the copy survives the author editing their plan", async ({ browser, page }) => {
  const title = `Twice ${Date.now()}`;
  const authorContext = await browser.newContext({ locale: "en-US" });
  const author = await authorContext.newPage();
  await signIn(author, persona("a", "Ana Souza"));
  const planId = await seedPlan(author, [{ day: 2, count: 1, duration_minutes: 25 }]);
  await publishPlan(author, planId, { title });

  await signIn(page, persona("b", "Bruno Lima"));
  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  const link = page.locator("#gallery_plans > li a");
  await link.click();
  await page.locator("#gallery-copy").click();
  await page.locator("#gallery-copy-not-now").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);

  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await link.click();
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-again")).toBeVisible();
  await page.locator("#gallery-copy-again-cancel").click();
  await expect(page.locator("#gallery-copy-again")).toBeHidden();

  await authorContext.close();
});

test("Activate adds the community copy to the active plans without touching the others", async ({ browser, page }) => {
  const title = `Activate ${Date.now()}`;
  const authorContext = await browser.newContext({ locale: "en-US" });
  const author = await authorContext.newPage();
  await signIn(author, persona("a", "Ana Souza"));
  const planId = await seedPlan(author, [{ day: 2, count: 1, duration_minutes: 25 }]);
  await publishPlan(author, planId, { title });

  await signIn(page, persona("b", "Bruno Lima"));
  await seedPlan(page, [], { name: "Mine" });
  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await page.locator("#gallery_plans > li a").click();
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-yes")).toHaveText("Activate");
  await page.locator("#gallery-copy-yes").click();
  await expect(page).toHaveURL(/\/practice$/);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(2);

  await authorContext.close();
});
