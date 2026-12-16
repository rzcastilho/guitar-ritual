import { test, expect, type Browser } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 037 US2: a publication appears in the gallery next to the team's plans, can be found by search and
// the source filter, shows its author's name (never an email) and marks the author's own plan.
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

type Author = { sub: string; email: string; name: string };

function persona(label: string, name: string): Author {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `community-${label}-${id}`, email: `community-${label}-${id}@example.com`, name };
}

async function publishAs(browser: Browser, author: Author, title: string) {
  const context = await browser.newContext({ locale: "en-US" });
  const page = await context.newPage();
  await signIn(page, author);
  const planId = await seedPlan(page, [
    { day: 1, count: 1, duration_minutes: 60 },
    { day: 3, count: 1, duration_minutes: 60 },
    { day: 5, count: 1, duration_minutes: 30 },
    { day: 6, count: 1, duration_minutes: 30 },
  ]);
  await publishPlan(page, planId, { title, level: "intermediate", topics: ["technique", "scales"] });
  return { context, page };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("SC-003: a second user finds the publication by title and sees author and load", async ({ browser, page }) => {
  const title = `Alpine ladder ${Date.now()}`;
  const author = persona("a", "Ana Souza");
  const { context } = await publishAs(browser, author, title);

  await signIn(page, persona("b", "Bruno Lima"));
  await openGallery(page);

  const started = Date.now();
  await page.locator("#gallery-q").fill(title.split(" ").slice(0, 2).join(" "));
  const card = page.locator("#gallery_plans > li", { hasText: title });
  await expect(card).toHaveCount(1);
  expect(Date.now() - started).toBeLessThan(30_000);

  await expect(card.locator("[data-role=author]")).toContainText("Ana Souza");
  await expect(card.locator("[data-role=totals]")).toContainText("4 days");
  await expect(card.locator("[data-own]")).toHaveCount(0);

  // No email anywhere on the page, not even in the source.
  expect(await page.content()).not.toContain(author.email);
  await context.close();
});

test("the source filter rides in the address and separates team plans from publications", async ({ browser, page }) => {
  const title = `Source split ${Date.now()}`;
  const { context } = await publishAs(browser, persona("a", "Ana Souza"), title);

  await signIn(page, persona("b", "Bruno Lima"));
  await openGallery(page);
  await expect(page.locator("#gallery-source")).toBeVisible();
  await expect(page.locator("#gallery-source-all")).toBeChecked();

  await page.locator("label.segmented-option:has(#gallery-source-community)").click();
  await expect(page).toHaveURL(/source=community/);
  await expect(page.locator("#gallery_plans > li", { hasText: title })).toHaveCount(1);
  await expect(page.locator("a[href^='/gallery/plans/']")).toHaveCount(0);

  await page.locator("label.segmented-option:has(#gallery-source-team)").click();
  await expect(page).toHaveURL(/source=team/);
  await expect(page.locator("#gallery_plans > li", { hasText: title })).toHaveCount(0);
  await expect(page.locator("a[href^='/gallery/plans/']").first()).toBeVisible();

  // The address restores the filter after a reload.
  await page.goto("/gallery?source=community");
  await expect(page.locator("#gallery-source-community")).toBeChecked();
  await expect(page.locator("#gallery_plans > li", { hasText: title })).toHaveCount(1);
  await context.close();
});

test("the author sees their own publication marked Yours; others do not", async ({ page }) => {
  const title = `Own mark ${Date.now()}`;
  await signIn(page, persona("a", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }]);
  await publishPlan(page, planId, { title });

  await openGallery(page, "?source=community");
  const card = page.locator("#gallery_plans > li", { hasText: title });
  await expect(card.locator("[data-own]")).toHaveText("Yours");

  await card.locator("a").click();
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator("#gallery-plan-own")).toBeVisible();
});

test("the detail shows the week and the exercises read-only, and the exercise opens", async ({ browser, page }) => {
  const title = `Detail view ${Date.now()}`;
  const { context } = await publishAs(browser, persona("a", "Ana Souza"), title);

  await signIn(page, persona("b", "Bruno Lima"));
  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await page.locator("#gallery_plans > li a").click();

  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator("#gallery-plan-totals")).toContainText("Ana Souza");
  await expect(page.locator("#gallery-week")).toBeVisible();
  await expect(page.locator("#gallery-copy")).toBeVisible();

  await page.locator("[id^='gallery-exercise-'][id$='-open']").first().click();
  await expect(page.locator("#gallery-exercise")).toBeVisible();
  await page.locator("#gallery-exercise-back").click();
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);

  await page.goto("/gallery/publications/not-a-plan");
  await expect(page.locator("#gallery-unavailable")).toBeVisible();
  await context.close();
});

