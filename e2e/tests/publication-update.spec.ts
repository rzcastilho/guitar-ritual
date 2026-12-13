import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, editPlanBlock, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 038 US2: the author updates a publication with the plan's current state; the gallery keeps the
// old version until the confirmation, and a plan changed since the preview is refused with a
// refreshed preview. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function persona(page: Page, label: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await signIn(page, { sub: `update-${label}-${id}`, email: `update-${label}-${id}@example.com`, name: "Update Author" });
}

async function detailHref(page: Page, planId: string) {
  await page.goto(`/plan/${planId}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  return (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
}

test("an unpublished change is marked, previewed, confirmed, and the detail shows the new week at the same address", async ({ page }) => {
  const title = `Update ${Date.now()}`;
  await persona(page, "a");
  const planId = await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 20 }]);
  await publishPlan(page, planId, { title });
  const href = await detailHref(page, planId);
  await expect(page.locator("#plan-unpublished-changes")).toHaveCount(0);

  await page.goto(href);
  const before = await page.locator("#gallery-week").innerText();

  await editPlanBlock(page, planId, 2);
  await page.goto(`/plan/${planId}`);
  await expect(page.locator("#plan-unpublished-changes")).toBeVisible();
  await page.goto(href);
  expect(await page.locator("#gallery-week").innerText(), "the gallery keeps the old version").toBe(before);

  await page.goto(`/plan/${planId}`);
  await page.locator("#plan-update-publication").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}/publish/update$`));
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#publish-title")).toHaveValue(title);
  await page.locator("#publish-description").fill("A fresh description");
  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-not-published")).toBeVisible();
  await expect(page.locator("#publish-update-note")).toBeVisible();
  await expect(page.locator("#publish-confirm")).toContainText("Update publication");
  await page.locator("#publish-confirm").click();

  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#plan-action-status")).toHaveAttribute("role", "status");
  await expect(page.locator("#plan-action-status")).toContainText("updated");
  await expect(page.locator("#plan-unpublished-changes")).toHaveCount(0);

  await page.goto(href);
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator("#gallery-plan-description")).toContainText("A fresh description");
  expect(await page.locator("#gallery-week").innerText()).not.toBe(before);
});

test("a plan changed between the preview and the confirmation is refused and previewed again", async ({ page }) => {
  const title = `Changed ${Date.now()}`;
  await persona(page, "b");
  const planId = await seedPlan(page, [{ day: 3, count: 1, duration_minutes: 20 }]);
  await publishPlan(page, planId, { title });

  await page.goto(`/plan/${planId}/publish/update`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-preview")).toBeVisible();
  await expect(page.locator("#publish-changed")).toHaveCount(0);

  await editPlanBlock(page, planId, 3);

  await page.locator("#publish-confirm").click();
  await expect(page.locator("#publish-changed")).toBeVisible();
  await expect(page.locator("#publish-changed")).toHaveAttribute("role", "status");
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}/publish/update$`));

  await page.locator("#publish-confirm").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#plan-unpublished-changes")).toHaveCount(0);
});

test("an update keeps the gallery position and a plan that was never published has no update page", async ({ page }) => {
  const stamp = `Order${Date.now()}`;
  const first = `${stamp} first`;
  const second = `${stamp} second`;
  await persona(page, "c");
  const firstId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }], { name: first });
  const secondId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }], { name: second });
  const neverId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }], { name: "Never" });
  await publishPlan(page, firstId, { title: first });
  await publishPlan(page, secondId, { title: second });

  await editPlanBlock(page, firstId, 1);
  await page.goto(`/plan/${firstId}/publish/update`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#publish-continue").click();
  await page.locator("#publish-confirm").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${firstId}$`));

  await openGallery(page, `?source=community&q=${stamp}`);
  const titles = await page.locator("#gallery_plans > li").allInnerTexts();
  expect(titles[0]).toContain(second);
  expect(titles[1]).toContain(first);

  await page.goto(`/plan/${neverId}/publish/update`);
  await expect(page).toHaveURL(new RegExp(`/plan/${neverId}$`));
});
