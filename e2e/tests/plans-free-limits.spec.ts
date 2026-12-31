import { test, expect, type Page } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { openPlans } from "../support/plans";
import { deleteAllPlans, loadStarterPlans, plan, pushPlans } from "../support/gallery";
import { clip, mintTeamToken, template, variation } from "../support/templates";
import { removeClip } from "../support/clips";

// Feature 068, US1: plan refusals explain themselves (AC2, AC3). Gallery data is global, so serial.
test.describe.configure({ mode: "serial" });

const FREE_PLANS = 3;
// Own-exercise count the Free account holds; the seed endpoint needs a number, the assertions
// compare against what the page shows.
const FREE_EXERCISES = 30;
// More than the Free per-exercise limits of 3 clips and 1 tablature, so the copy proves it arrives whole.
const COPIED_CLIPS = 5;
const COPIED_TABLATURES = 2;

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

const setTier = (page: Page, tier: "free" | "pro") => post(page, "/__test__/tier", { tier });
const seedPlans = (page: Page, count: number, active: number) =>
  post(page, "/__test__/seed/plans", { count: String(count), active: String(active) });

test.beforeEach(async ({ page, request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
  await signInFresh(page);
  await page.goto("/exercises");
});

test("a fourth plan is refused by create, duplicate and gallery copy, with the notice", async ({ page }) => {
  await seedPlans(page, FREE_PLANS, 1);
  await setTier(page, "free");
  await openPlans(page);
  await expect(page.locator("#plans-list > li")).toHaveCount(FREE_PLANS);

  await page.locator("#plans-new").click();
  const notice = page.locator("#plans-limit-notice");
  await expect(notice).toBeVisible();
  await expect(notice).toContainText(String(FREE_PLANS));
  await expect(page.locator("#flash-error")).toHaveCount(0);

  await page.locator("#plans-list > li").first().locator("button[id^='plans-duplicate-']").click();
  await expect(notice).toBeVisible();
  await expect(page.locator("#plans-list > li")).toHaveCount(FREE_PLANS);

  await page.goto("/gallery/plans/pentatonic-starter");
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#plans-limit-notice")).toBeVisible();
  await expect(page.locator("#gallery-copy-question")).toBeHidden();

  await openPlans(page);
  await expect(page.locator("#plans-list > li")).toHaveCount(FREE_PLANS);
});

test("a second activation is refused with the deactivate hint", async ({ page }) => {
  await seedPlans(page, FREE_PLANS, 1);
  await setTier(page, "free");
  await openPlans(page);

  await page.locator("#plans-list > li:not([data-active]) button[id^='plans-activate-']").first().click();

  await expect(page.locator("#active-plans-limit-notice")).toBeVisible();
  await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(1);
});

test("a Pro account sees no notice at the Free count", async ({ page }) => {
  await seedPlans(page, FREE_PLANS, 1);
  await openPlans(page);

  await page.locator("#plans-list > li:not([data-active]) button[id^='plans-activate-']").first().click();

  await expect(page.locator("#plans-limit-notice, #active-plans-limit-notice")).toHaveCount(0);
  await expect(page.locator("#plans-list > li[data-active]")).toHaveCount(2);
});

// 068 US2: a gallery copy arrives whole on Free, outside the own-exercise count (AC1-AC3).
test("a Free account at the exercise limit copies a plan whole; its extras stay but cannot grow", async ({ page, request }) => {
  const stamp = Date.now();
  const rich = `rich-${stamp}`;
  const plain = `plain-${stamp}`;
  const planKey = `free-copy-${stamp}`;
  const richName = `Rico ${stamp}`;

  const token = await mintTeamToken(request);
  await pushPlans(
    request,
    token,
    [
      plan(planKey, `Plano completo ${stamp}`, {
        blocks: [
          { template: rich, day: 1, position: 1, duration_minutes: 10, start_bpm: 60, target_bpm: 80 },
          { template: plain, day: 1, position: 2, duration_minutes: 10, start_bpm: 60, target_bpm: 80 },
        ],
      }),
    ],
    [
      template(rich, richName, {
        clips: Array.from({ length: COPIED_CLIPS }, (_, n) => clip({ name: `Clip ${n + 1}` })),
        tablatures: Array.from({ length: COPIED_TABLATURES }, (_, n) => variation(`Tab ${n + 1}`)),
      }),
      template(plain, `Simples ${stamp}`),
    ],
  );

  await post(page, "/__test__/seed/exercises", { count: String(FREE_EXERCISES), touch_order: "asc" });
  await seedPlans(page, FREE_PLANS - 1, 0);
  await setTier(page, "free");

  await page.goto(`/gallery/plans/${planKey}`);
  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-question")).toBeVisible();
  await page.locator("#gallery-copy-yes").click();
  await expect(page).toHaveURL(/\/practice$/);
  await expect(page.locator("#flash-error")).toHaveCount(0);

  // Both exercises arrived, on top of the 30 the account already held.
  await page.goto("/exercises");
  await expect(page.locator("#exercises-heading")).toBeVisible();
  const copied = page.locator("#exercises-mine-list li", { hasText: richName });
  await expect(copied).toHaveCount(1);
  await expect(page.locator("#exercises-mine-list li", { hasText: `Simples ${stamp}` })).toHaveCount(1);

  // The copy keeps every clip and tablature, and the extras cannot grow.
  await copied.locator("a[id^='edit-']").click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator(".clip-row")).toHaveCount(COPIED_CLIPS);
  await expect(page.locator("#add-clip")).toBeDisabled();
  await expect(page.locator("#clips-limit-notice")).toBeVisible();

  await removeClip(page, 0);
  await expect(page.locator(".clip-row")).toHaveCount(COPIED_CLIPS - 1);
});
