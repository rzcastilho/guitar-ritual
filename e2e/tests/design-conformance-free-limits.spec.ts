import { test, expect, type Page } from "@playwright/test";
import { brandX, expectedBrandX, mainContentBox } from "../support/container";
import { expectNoPageHScroll } from "../support/layout";
import { fillExercise, openList, openNewExercise, signInFresh } from "../support/exercises";
import { loadStarterPlans } from "../support/gallery";
import { openPlans } from "../support/plans";
import { WEDNESDAY_NOON_UTC, openProgress, seedCompletedSessions } from "../support/progress";
import { openPractice } from "../support/practice";
import { openRecorder, recordFor, recorder } from "../support/recorder";
import { expectTargetsLargeEnough } from "../support/targets";
import { emulateScheme, type Scheme } from "../support/theme";

// Feature 068 (design system, Principle VIII): the limit notices and the read-only Tags of every
// touched route keep the container, the 1360 content width, no sideways scroll and 44-point targets,
// at 1440 and 320, in light and dark. Each state is built once, then measured in every combination.
// The counts below are only seed sizes; the assertions never compare against a limit.

const SEED_EXERCISES = 40;
const SEED_PLANS = 6;
const SEED_ACTIVE = 2;
const OLDEST_MONDAY = "2026-10-05";

const VIEWS = [
  { width: 1440, height: 900 },
  { width: 320, height: 800 },
] as const;
const SCHEMES: Scheme[] = ["light", "dark"];

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

const setTier = (page: Page, tier: "free" | "pro") => post(page, "/__test__/tier", { tier });

// The state is on screen when this runs; it is measured at 1440 and 320, light and dark.
async function expectConformant(page: Page, notice: string) {
  for (const scheme of SCHEMES) {
    await emulateScheme(page, scheme);
    for (const { width, height } of VIEWS) {
      await test.step(`${width} ${scheme}`, async () => {
        await page.setViewportSize({ width, height });
        await expect(page.locator(notice).first()).toBeVisible();
        if (width === 1440) {
          expect(Math.abs((await brandX(page)) - (await expectedBrandX(page)))).toBeLessThanOrEqual(2);
          expect(Math.abs((await mainContentBox(page)).width - 1360)).toBeLessThanOrEqual(2);
        }
        await expectNoPageHScroll(page);
        await expectTargetsLargeEnough(page);
      });
    }
  }
}

test.describe("free limits: exercises", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await page.goto("/exercises");
    await post(page, "/__test__/seed/exercises", { count: String(SEED_EXERCISES), touch_order: "asc" });
    await setTier(page, "free");
  });

  test("the list with the read-only Tag", async ({ page }) => {
    await openList(page);
    await expectConformant(page, "[id^='exercise-read-only-tag-']");
  });

  test("the editor with the limit notice and the typed form kept", async ({ page }) => {
    await openNewExercise(page);
    await fillExercise(page, { name: "Typed exercise", instructions: "Typed notes" });
    await page.locator("#save-exercise").click();
    await expect(page.locator("#exercise-limit-notice")).toBeFocused();
    await expectConformant(page, "#exercise-limit-notice");
  });

  test("the read-only editor", async ({ page }) => {
    await openList(page);
    await page.locator("#exercises li:has-text('Seed 001') a[id^='edit-']").click();
    await expect(page.locator("#exercise-read-only-notice")).toBeVisible();
    await expectConformant(page, "#exercise-read-only-notice");
  });
});

test.describe("free limits: plans", () => {
  test.beforeEach(async ({ page, request }) => {
    await loadStarterPlans(request);
    await signInFresh(page);
    await page.goto("/exercises");
    await post(page, "/__test__/seed/plans", { count: String(SEED_PLANS), active: String(SEED_ACTIVE) });
    await setTier(page, "free");
  });

  test("my plans with the Tags and the create refusal", async ({ page }) => {
    await openPlans(page);
    await page.locator("#plans-new").click();
    await expect(page.locator("#plans-limit-notice")).toBeVisible();
    await expectConformant(page, "#plans-limit-notice");
    await expectConformant(page, "[id^='plans-read-only-tag-']");
  });

  test("a read-only plan", async ({ page }) => {
    await openPlans(page);
    await page.locator("#plans-list > li").filter({ has: page.locator("[id^='plans-read-only-tag-']") }).first().locator("a[id^='plans-open-']").click();
    await expect(page.locator("#plan-read-only-notice")).toBeVisible();
    await expectConformant(page, "#plan-read-only-notice");
    await expectConformant(page, "#plan-read-only-tag");
  });

  test("the gallery copy refusal", async ({ page }) => {
    await page.goto("/gallery/plans/pentatonic-starter");
    await page.locator("#gallery-copy").click();
    await expect(page.locator("#plans-limit-notice")).toBeVisible();
    await expectConformant(page, "#plans-limit-notice");
  });
});

test.describe("free limits: progress", () => {
  test.use({ timezoneId: "UTC" });

  test("the history notice", async ({ page }) => {
    await page.clock.install({ time: WEDNESDAY_NOON_UTC });
    await signInFresh(page);
    await seedCompletedSessions(page, [OLDEST_MONDAY]);
    await setTier(page, "free");
    await openProgress(page);
    await page.goto(`/progress?week=${OLDEST_MONDAY}`);
    await expect(page.locator("#progress-history-limit")).toBeVisible();
    await expectConformant(page, "#progress-history-limit");
  });
});

test.describe("free limits: practice", () => {
  test.use({ timezoneId: "America/Sao_Paulo" });

  test("the kept-takes notice", async ({ page }) => {
    await openRecorder(page);
    await setTier(page, "free");
    await openPractice(page);
    const limit = Number(await page.locator("#practice-engine").getAttribute("data-max-kept-takes"));
    for (let kept = 0; kept < limit; kept += 1) {
      await recordFor(page, 1000);
      await page.locator("#recorder-keep").click();
      await expect(recorder(page)).toHaveAttribute("data-phase", "ready");
    }
    await page.locator("#recorder-start").click();
    await expect(page.locator("#recorder-kept-limit-notice")).toBeVisible();
    await expectConformant(page, "#recorder-kept-limit-notice");
  });
});
