import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { seedPlan } from "../support/plans";

// 037 US3: at most five publications per rolling 24 hours; the sixth is refused with the wait and
// creates nothing. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("the sixth publication in a day is refused and nothing is created", async ({ page }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  // Only digits in the searched words: the search tokenizer splits mixed alphanumerics differently.
  const stamp = Date.now();
  await signIn(page, { sub: `limit-${id}`, email: `limit-${id}@example.com`, name: "Rita Limit" });

  for (let n = 1; n <= 5; n++) {
    const planId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 15 }]);
    await publishPlan(page, planId, { title: `Limit ${stamp} ${n}` });
  }

  const sixth = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 15 }]);
  await page.goto(`/plan/${sixth}/publish`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#publish-title").fill(`Limit ${stamp} 6`);
  await page.locator("#publish-description").fill("One too many");
  await page.locator("label.chip:has(#publish-level-beginner)").click();
  await page.locator("label.chip:has(#publish-topic-technique)").click();
  await page.locator("#publish-continue").click();
  await page.locator("#publish-confirm").click();

  const error = page.locator("#publish-error");
  await expect(error).toBeVisible();
  await expect(error).toHaveAttribute("role", "alert");
  await expect(error).toContainText("5");
  await expect(page).toHaveURL(new RegExp(`/plan/${sixth}/publish$`));

  await page.goto(`/plan/${sixth}`);
  await expect(page.locator("#plan-published")).toHaveCount(0);
  await expect(page.locator("#plan-publish")).toBeVisible();

  await openGallery(page, `?source=community&q=${encodeURIComponent(`Limit ${stamp}`)}`);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(5);
});
