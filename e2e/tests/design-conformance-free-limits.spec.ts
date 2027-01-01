import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { brandX, expectedBrandX, mainContentBox } from "../support/container";
import { expectNoPageHScroll } from "../support/layout";
import { fillExercise, openList, openNewExercise, signInFresh } from "../support/exercises";
import { loadStarterPlans } from "../support/gallery";
import { openPlanBoard, openPlans, seedPlan } from "../support/plans";
import { WEDNESDAY_NOON_UTC, openProgress, seedCompletedSessions } from "../support/progress";
import { TUESDAY_NOON, openPractice } from "../support/practice";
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
async function expectConformant(page: Page, notice: string, { targets = true } = {}) {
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
        if (targets) await expectTargetsLargeEnough(page);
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

// Feature 069 (design system, Principle VIII): on a Free account the Pro tag (02 §8, Tag) and the
// Pro explanation (02 §8, Informational notice, in the flow, no dialog) keep the container, no
// sideways scroll and 44-point targets at 1440 and 320, in light and dark; both pass the contrast rule,
// the marked control shows a focus indicator, and the explanation never sits over the timer.

async function expectProContrast(page: Page, ...selectors: string[]) {
  for (const scheme of SCHEMES) {
    await emulateScheme(page, scheme);
    for (const { width, height } of VIEWS) {
      await page.setViewportSize({ width, height });
      let axe = new AxeBuilder({ page }).withRules(["color-contrast"]);
      for (const selector of selectors) axe = axe.include(selector);
      const results = await axe.analyze();
      expect(results.violations, `${width} ${scheme}`).toEqual([]);
    }
  }
}

async function expectFocusIndicator(page: Page, control: string) {
  const handle = await page.locator(control).elementHandle();
  await handle!.scrollIntoViewIfNeeded();
  await handle!.focus();
  await page.keyboard.press("Shift+Tab");
  await page.keyboard.press("Tab");
  const shown = await handle!.evaluate((e) => {
    const s = getComputedStyle(e);
    return (s.outlineStyle !== "none" && parseFloat(s.outlineWidth) > 0) || s.boxShadow !== "none";
  });
  expect(shown, `${control} shows a focus indicator`).toBe(true);
}

// The close button of the explanation is the only control the feature adds; the marked controls keep their own size.
async function expectCloseTarget(page: Page) {
  for (const { width, height } of VIEWS) {
    await page.setViewportSize({ width, height });
    const box = await page.locator("#pro-explanation-close").boundingBox();
    expect(box, `close at ${width}`).not.toBeNull();
    expect(box!.width).toBeGreaterThanOrEqual(43.5);
    expect(box!.height).toBeGreaterThanOrEqual(43.5);
  }
}

// The explanation lives in the flow: it may push the timer, never cover it.
async function expectNotOverTimer(page: Page) {
  const timer = await page.locator("#practice-timer").boundingBox();
  const notice = await page.locator("#pro-explanation").boundingBox();
  expect(timer).not.toBeNull();
  expect(notice).not.toBeNull();
  const apart = notice!.y >= timer!.y + timer!.height - 1 || timer!.y >= notice!.y + notice!.height - 1 || notice!.x >= timer!.x + timer!.width - 1 || timer!.x >= notice!.x + notice!.width - 1;
  expect(apart, "the explanation does not overlap the timer").toBe(true);
}

test.describe("pro tools: free states", () => {
  test.use({ locale: "en-US", timezoneId: "America/Sao_Paulo" });

  test("practice: the Note Reader well marked Pro with its explanation open", async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
    await setTier(page, "pro");
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["metronome", "note_reader"] }]);
    await setTier(page, "free");
    await openPractice(page);

    await expect(page.locator("#pro-tag-note_reader")).toHaveText("Pro");
    await page.locator("#note-reader-allow, #note-reader-start").first().click();
    await expect(page.locator("#pro-explanation")).toBeVisible();
    await expectNotOverTimer(page);
    await expectConformant(page, "#pro-tag-note_reader", { targets: false });
    await expectConformant(page, "#pro-explanation", { targets: false });
    await expectCloseTarget(page);
    await expectNotOverTimer(page);
    await expectProContrast(page, "#pro-tag-note_reader", "#pro-explanation");
    await expectFocusIndicator(page, "#pro-explanation-close");
    await expect(page.locator("#practice-timer")).toBeVisible();
  });

  test("editor: the audio Add marked Pro with its explanation open", async ({ page }) => {
    await signInFresh(page);
    await setTier(page, "free");
    await openNewExercise(page);

    await expect(page.locator("#add-audio-pro-tag")).toHaveText("Pro");
    await page.locator("#add-audio").click();
    await expect(page.locator("#pro-explanation")).toBeVisible();
    await expectConformant(page, "#add-audio-pro-tag");
    await expectConformant(page, "#pro-explanation", { targets: false });
    await expectCloseTarget(page);
    await expectProContrast(page, "#add-audio-pro-tag", "#pro-explanation");
    await expectFocusIndicator(page, "#add-audio");
  });

  test("plan: the Note Reader chip marked Pro with its explanation open", async ({ page }) => {
    await signInFresh(page);
    await setTier(page, "free");
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 15 }], { name: "Pro conformance", active: true });
    await openPlanBoard(page);
    await page.locator("#day-2 .plan-block-select").first().click();

    await expect(page.locator("#block-note_reader-pro-tag")).toHaveText("Pro");
    await page.locator("#block-note_reader").click();
    await expect(page.locator("#pro-explanation")).toBeVisible();
    await expectConformant(page, "#block-note_reader-pro-tag");
    await expectConformant(page, "#pro-explanation", { targets: false });
    await expectCloseTarget(page);
    await expectProContrast(page, "#block-note_reader-pro-tag", "#pro-explanation");
    await expectFocusIndicator(page, "#block-note_reader");
  });
});
