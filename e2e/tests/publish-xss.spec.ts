import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 037 US3 (SC-004): markup typed by an author is shown literally in the preview, the gallery card
// and the detail view, and never runs. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("script and markup in the title and description stay literal everywhere", async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const title = `<script>window.__xss = 1</script>X${id}`;
  const description = `<img src=x onerror="window.__xss = 2">Bold <b>claim</b>`;
  const dialogs: string[] = [];
  page.on("dialog", async (dialog) => {
    dialogs.push(dialog.message());
    await dialog.dismiss();
  });

  await signIn(page, { sub: `xss-${id}`, email: `xss-${id}@example.com`, name: "<i>Eve</i>" });
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }]);

  // Preview: the form values are shown, not interpreted.
  await page.goto(`/plan/${planId}/publish`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#publish-title").fill(title);
  await page.locator("#publish-description").fill(description);
  await page.locator("label.chip:has(#publish-level-beginner)").click();
  await page.locator("label.chip:has(#publish-topic-technique)").click();
  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-preview")).toBeVisible();
  await expect(page.locator("#publish-preview-title")).toHaveText(title);
  await expect(page.locator("#publish-preview img[src='x']")).toHaveCount(0);
  await page.locator("#publish-confirm").click();
  await expect(page.locator("#plan-published")).toBeVisible();

  // Gallery card and detail.
  await openGallery(page, `?source=community&q=${encodeURIComponent(`X${id}`)}`);
  const card = page.locator("#gallery_plans > li");
  await expect(card).toHaveCount(1);
  await expect(card).toContainText("<script>window.__xss = 1</script>");
  await expect(card.locator("script, img")).toHaveCount(0);

  await card.locator("a").click();
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator("#gallery-plan-description")).toContainText("<b>claim</b>");
  await expect(page.locator("#gallery-plan-description b, #gallery-plan-description img")).toHaveCount(0);
  await expect(page.locator("#gallery-plan-totals")).toContainText("<i>Eve</i>");
  await expect(page.locator("#gallery-plan-totals i")).toHaveCount(0);

  // 038: the update step shows the stored markup literally in its prefilled form and its preview.
  await page.goto(`/plan/${planId}/publish/update`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#publish-title")).toHaveValue(title);
  await expect(page.locator("#publish-description")).toHaveValue(description);
  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-preview-title")).toHaveText(title);
  await expect(page.locator("#publish-preview img[src='x']")).toHaveCount(0);
  await page.locator("#publish-confirm").click();
  await expect(page.locator("#plan-action-status")).toBeVisible();
  await page.goto(`/plan/${planId}`);
  await expect(page.locator("#plan-withdraw")).toBeVisible();
  await page.locator("#plan-withdraw").click();
  await expect(page.locator("#plan-withdraw-heading")).toBeVisible();
  await expect(page.locator("#plan-withdraw-heading script, #plan-withdraw-heading img")).toHaveCount(0);

  expect(await page.evaluate(() => (window as unknown as { __xss?: number }).__xss)).toBeUndefined();
  expect(dialogs).toEqual([]);
});
