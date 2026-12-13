import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery } from "../support/gallery";
import { seedPlan, stepper } from "../support/plans";

// 037 US1 end to end: the form, the exact preview, the confirmation, the snapshot, the refusal
// of a stale preview and the double submit. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function persona(page: Page, label: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await signIn(page, { sub: `flow-${label}-${id}`, email: `flow-${label}-${id}@example.com`, name: "Flow Author" });
}

async function fillForm(page: Page, title: string) {
  await page.goto(`${page.url().split("/publish")[0]}/publish`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#publish-title").fill(title);
  await page.locator("#publish-description").fill(`About ${title}`);
  await page.locator("label.chip:has(#publish-level-beginner)").click();
  await page.locator("label.chip:has(#publish-topic-technique)").click();
}

/** Changes the duration of the day's block on a second tab of the same session. */
async function editPlan(page: Page, planId: string, day: number) {
  const other = await page.context().newPage();
  await other.goto(`/plan/${planId}`);
  await expect(other.locator(".phx-connected").first()).toBeVisible();
  await other.locator(`#day-${day} .plan-block-select`).first().click();
  await stepper(other, "duration", "increase");
  await expect(other.locator("#block-duration")).toHaveValue("25");
  await other.close();
}

test("publishing takes one pass through the form and the preview, and a later edit leaves the publication unchanged", async ({ page }) => {
  const started = Date.now();
  const title = `Flow ${Date.now()}`;
  await persona(page, "a");
  const planId = await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 20 }]);

  await page.goto(`/plan/${planId}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#plan-publish").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}/publish$`));
  await fillForm(page, title);
  await page.locator("#publish-continue").click();

  await expect(page.locator("#publish-preview-title")).toHaveText(title);
  await expect(page.locator("#publish-not-published")).toBeVisible();
  await page.locator("#publish-confirm").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#plan-published")).toBeVisible();
  await expect(page.locator("#plan-publish")).toHaveCount(0);
  expect(Date.now() - started, "the whole journey takes under two minutes").toBeLessThan(120_000);

  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  await page.goto(href);
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator("#day-2-total, #gallery-week")).not.toHaveCount(0);
  const before = await page.locator("#gallery-week").innerText();

  await editPlan(page, planId, 2);
  await page.goto(href);
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  expect(await page.locator("#gallery-week").innerText()).toBe(before);
});

test("a plan changed since the preview is refused and the refreshed preview is shown", async ({ page }) => {
  const title = `Stale ${Date.now()}`;
  await persona(page, "b");
  const planId = await seedPlan(page, [{ day: 3, count: 1, duration_minutes: 20 }]);

  await page.goto(`/plan/${planId}/publish`);
  await fillForm(page, title);
  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-preview")).toBeVisible();
  await expect(page.locator("#publish-changed")).toHaveCount(0);

  await editPlan(page, planId, 3);

  await page.locator("#publish-confirm").click();
  await expect(page.locator("#publish-changed")).toBeVisible();
  await expect(page.locator("#publish-changed")).toHaveAttribute("role", "status");
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}/publish$`));
  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(0);

  await page.goBack();
  await page.goto(`/plan/${planId}/publish`);
  await fillForm(page, title);
  await page.locator("#publish-continue").click();
  await page.locator("#publish-confirm").click();
  await expect(page.locator("#plan-published")).toBeVisible();
});

test("a double submit publishes once", async ({ page }) => {
  const title = `Double ${Date.now()}`;
  await persona(page, "c");
  const planId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 15 }]);

  await page.goto(`/plan/${planId}/publish`);
  await fillForm(page, title);
  await page.locator("#publish-continue").click();
  const confirm = page.locator("#publish-confirm");
  await expect(confirm).toBeVisible();
  await confirm.dblclick({ force: true }).catch(() => undefined);
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#plan-published")).toBeVisible();

  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(1);
});
