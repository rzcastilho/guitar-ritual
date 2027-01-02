import { test, expect, type Page } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deletePlanTwice, openPlans } from "../support/plans";

// Feature 068, US3 + US6 (AC1, AC2): a Pro account moved to Free keeps everything, with a derived
// editable set and one effectively active plan; returning to Pro restores the stored set. The counts
// below are the seed sizes and the Free plan limit the browser is asserted against.
const TOTAL_PLANS = 12;
const STORED_ACTIVE = 3;
const TOTAL_EXERCISES = 40;
const FREE_PLANS = 3;

const READ_ONLY_TAGS = "[id^='plans-read-only-tag-']";

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

// "Seed plan 1" is a prefix of 10, 11 and 12: match the plan name exactly.
const planRow = (page: Page, number: number) =>
  page.locator("#plans-list > li").filter({
    has: page.locator("[id^='plans-name-']", { hasText: new RegExp(`^\\s*Seed plan ${number}\\s*$`) }),
  });

const setTier = (page: Page, tier: "free" | "pro") => post(page, "/__test__/tier", { tier });

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await page.goto("/exercises");
  await post(page, "/__test__/seed/plans", { count: String(TOTAL_PLANS), active: String(STORED_ACTIVE) });
  await post(page, "/__test__/seed/exercises", { count: String(TOTAL_EXERCISES), touch_order: "asc" });
  await setTier(page, "free");
});

test("on Free the three newest plans are editable, the rest read-only, one plan is active", async ({ page }) => {
  await openPlans(page);

  await expect(page.locator("#plans-list > li")).toHaveCount(TOTAL_PLANS);
  await expect(page.locator(READ_ONLY_TAGS)).toHaveCount(TOTAL_PLANS - FREE_PLANS);
  await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(1);
  // The seeders write a newer `updated_at` for each later plan.
  await expect(planRow(page, 12).locator(READ_ONLY_TAGS)).toHaveCount(0);
  await expect(planRow(page, 12).locator("button[id^='plans-rename-']")).toBeVisible();
  await expect(planRow(page, 1).locator(READ_ONLY_TAGS)).toHaveCount(1);
  await expect(planRow(page, 1).locator("button[id^='plans-rename-']")).toHaveCount(0);
});

test("a read-only plan opens, can be practised, and shows no editing", async ({ page }) => {
  await openPlans(page);
  await planRow(page, 1).locator("a[id^='plans-open-']").click();

  await expect(page.locator("#plan-heading")).toHaveText("Seed plan 1");
  const notice = page.locator("#plan-read-only-notice");
  await expect(notice).toBeVisible();
  await expect(notice).toHaveAttribute("role", "alert");
  await expect(page.locator("#practice-today")).toBeVisible();
  await expect(page.locator("#plan-library")).toHaveCount(0);
});

test("a read-only plan can be activated and deleted; deleting an editable one promotes the next", async ({ page }) => {
  await openPlans(page);

  // The one effectively active plan makes room, then a read-only plan takes its place.
  await planRow(page, 1).locator("button[id^='plans-deactivate-']").click();
  await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(0);
  await planRow(page, 2).locator("button[id^='plans-activate-']").click();
  await expect(planRow(page, 2).locator("[id^='plans-active-tag-']")).toBeVisible();

  // Deleting a read-only plan is allowed and promotes nothing: the editable set stays the same.
  await deletePlanTwice(page, planRow(page, 3).locator("button[id^='plans-delete-']"));
  await expect(page.locator("#plans-list > li")).toHaveCount(TOTAL_PLANS - 1);
  await expect(page.locator(READ_ONLY_TAGS)).toHaveCount(TOTAL_PLANS - 1 - FREE_PLANS);

  // Deleting an editable plan promotes the next read-only one: it loses its Tag.
  await expect(planRow(page, 9).locator(READ_ONLY_TAGS)).toHaveCount(1);
  await deletePlanTwice(page, planRow(page, 12).locator("button[id^='plans-delete-']"));
  await expect(page.locator("#plans-list > li")).toHaveCount(TOTAL_PLANS - 2);
  await expect(planRow(page, 9).locator(READ_ONLY_TAGS)).toHaveCount(0);
  await expect(page.locator(READ_ONLY_TAGS)).toHaveCount(TOTAL_PLANS - 2 - FREE_PLANS);
});

test("returning to Pro shows the stored active plans again and no Tag", async ({ page }) => {
  await openPlans(page);
  await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(1);

  await setTier(page, "pro");
  await openPlans(page);

  await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(STORED_ACTIVE);
  await expect(page.locator(READ_ONLY_TAGS)).toHaveCount(0);
});
