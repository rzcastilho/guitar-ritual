import { test, expect } from "@playwright/test";
import { PLAN_WIDTHS, expectNoPageHScroll } from "../support/layout";
import { addFromLibrary, createExercise, openPlanBoard, seedPlan, signInFresh, stepper, weekCard } from "../support/plans";

// Plan screen rebuild (015). US1: the week at a glance.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

// 245 minutes over five days.
const WEEK = [
  { day: 1, count: 3, duration_minutes: 15 },
  { day: 2, count: 4, duration_minutes: 10 },
  { day: 3, count: 2, duration_minutes: 20 },
  { day: 4, count: 8, duration_minutes: 5 },
  { day: 5, count: 4, duration_minutes: 20 },
];

const box = async (page: import("@playwright/test").Page, selector: string) => {
  const result = await page.locator(selector).first().boundingBox();
  expect(result, selector).not.toBeNull();
  return result!;
};

test.describe("US1 — the week at a glance", () => {
  test("header, stats, seven days, rest days and initial selection", async ({ page }) => {
    await page.clock.install({ time: new Date("2026-12-09T15:00:00Z") }); // Wednesday
    await seedPlan(page, WEEK);
    await openPlanBoard(page);

    await expect(page.locator("#plan-intro")).toBeVisible();
    await expect(page.locator("#week-total")).toHaveText("4h 05");
    await expect(page.locator("#study-days")).toHaveText("5 de 7");
    await expect(page.locator("#practice-today")).toBeVisible();

    await expect(page.locator("#plan-week .plan-day")).toHaveCount(7);
    await expect(page.locator("#day-6")).toHaveAttribute("data-rest", "true");
    await expect(page.locator("#day-6 .plan-rest-label")).toHaveText("Descanso");
    await expect(page.locator("#day-6-total")).toHaveText("Livre");

    // Today is a word and aria-current; it is also the selected day, with no block selected.
    await expect(page.locator("#day-3-total")).toHaveText("40 min · hoje");
    await expect(page.locator("#day-3-select")).toHaveAttribute("aria-current", "date");
    await expect(page.locator("#day-3-select")).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator(".plan-board [aria-pressed='true']")).toHaveCount(1);
    await expect(page.locator("#block-panel-empty")).toBeVisible();
  });

  test("the library comes first, then the week, and the only way to other plans is the My plans link", async ({ page }) => {
    await seedPlan(page, WEEK);
    await openPlanBoard(page);
    await page.setViewportSize({ width: 600, height: 900 });

    const library = await box(page, "#plan-library");
    const main = await box(page, "#plan-main");
    // 045 (L8): the library sits above the week.
    expect(library.y + library.height).toBeLessThanOrEqual(main.y + 1);
    await expect(page.locator("#plan-my-plans")).toHaveAttribute("href", "/plans");
    await expect(page.locator("#plan-list, #plan-items")).toHaveCount(0);
  });

  test("selecting a block or a day shifts nothing", async ({ page }) => {
    // Monday: today is the first column, so the week card barely scrolls to it on load; with
    // reduced motion that scroll is instant and done before the boxes are measured.
    await page.clock.install({ time: new Date("2026-12-07T15:00:00Z") });
    await page.emulateMedia({ reducedMotion: "reduce" });
    await seedPlan(page, WEEK);
    await openPlanBoard(page);
    await page.setViewportSize({ width: 1440, height: 900 });

    const probes = ["#day-2", "#day-3", "#day-1 .plan-block:nth-child(2)", "#day-1 .plan-block:nth-child(3)"];
    const before = await Promise.all(probes.map((s) => box(page, s)));

    await page.locator("#day-1 .plan-block-select").first().click();
    const afterBlock = await Promise.all(probes.map((s) => box(page, s)));
    expect(afterBlock).toEqual(before);

    await page.locator("#day-2-select").click();
    const afterDay = await Promise.all(probes.map((s) => box(page, s)));
    expect(afterDay).toEqual(before);
  });

  test("pressing a block selects it and its day; pressing a day clears the block", async ({ page }) => {
    await seedPlan(page, WEEK);
    await openPlanBoard(page);

    await page.locator("#day-4 .plan-block-select").first().click();
    await expect(page.locator("#day-4-select")).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator("#day-4 .plan-block-select[aria-pressed='true']")).toHaveCount(1);

    await page.locator("#day-5-select").click();
    await expect(page.locator("#day-5-select")).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator(".plan-board .plan-block-select[aria-pressed='true']")).toHaveCount(0);
  });

  test("245 minutes is flagged, 240 is not", async ({ page }) => {
    await seedPlan(page, [
      { day: 2, count: 25, duration_minutes: 10 },
      { day: 4, count: 24, duration_minutes: 10 },
    ]);
    await openPlanBoard(page);
    await expect(page.locator("#day-2-total")).toHaveAttribute("data-over-limit", "true");
    await expect(page.locator("#day-4-total")).not.toHaveAttribute("data-over-limit", "true");
  });

  // #59 D: the block name wraps in full, as in the picture, so different blocks never read the same.
  test("a 60-character name wraps in full and keeps its full accessible name", async ({ page }) => {
    const name = "Arpejos em terças paralelas com troca de corda e palhetada a";
    expect(name.length).toBe(60);
    await createExercise(page, { name, duration: "15" });
    await seedPlan(page, []);
    await openPlanBoard(page);
    await page.setViewportSize({ width: 1440, height: 900 });
    await addFromLibrary(page, name);

    // The week is redrawn when the server confirms the add, which can detach the measured node
    // (its computed style is then empty): wait for the confirmed block and retry the measure.
    await expect(page.locator("#plan-week .plan-block .pending-meta")).toHaveCount(0);
    const nameLine = page.locator("#plan-week .plan-block-name").first();
    await expect
      .poll(() => nameLine.evaluate((e) => e.scrollHeight <= e.clientHeight + 1 && getComputedStyle(e).webkitLineClamp === "none"))
      .toBe(true);
    await expect(nameLine).toHaveText(name);
    await expect(page.getByRole("button", { name: new RegExp(name) }).first()).toBeVisible();
  });

  for (const width of PLAN_WIDTHS) {
    test(`no page-level horizontal scroll at ${width}`, async ({ page }) => {
      await seedPlan(page, WEEK);
      await page.setViewportSize({ width, height: 900 });
      await openPlanBoard(page);

      await expectNoPageHScroll(page);
      const card = await weekCard(page).evaluate((e) => ({ scroll: e.scrollWidth, client: e.clientWidth }));
      if (width < 920) expect(card.scroll).toBeGreaterThan(card.client);
    });
  }
});

test.describe("US2 — add exercises from the library", () => {
  test("two interactions add a block to the selected day and select it (SC-002)", async ({ page }) => {
    await createExercise(page, { name: "Escalas maiores", category: "technique" });
    await seedPlan(page);
    await openPlanBoard(page);

    await page.locator("#day-5-select").click();
    await expect(page.locator("#library-add-to strong")).toHaveText("Sexta");
    await expect(page.locator("#library-categories")).toBeVisible();

    await addFromLibrary(page, "Escalas maiores");

    const block = page.locator("#day-5 .plan-block").last();
    await expect(block).toContainText("Escalas maiores");
    await expect(block.locator("button").first()).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator("#week-total")).not.toHaveText("0 min");
    await expect(page.locator("#plan-save-indicator")).toContainText("Salvo");
  });

  test("a category chip filters, and no results offers Clear filters", async ({ page }) => {
    await createExercise(page, { name: "Escalas maiores", category: "technique" });
    await seedPlan(page);
    await openPlanBoard(page);

    await expect(page.locator("#library-category-all")).toHaveAttribute("aria-pressed", "true");
    await page.locator("#library-category-theory").click();
    await expect(page.locator("#library-no-results")).toBeVisible();
    await page.locator("#library-clear-filters").click();
    await expect(page.locator("#library-items li")).toHaveCount(1);
    await expect(page.locator("#library-category-all")).toHaveAttribute("aria-pressed", "true");
  });
});

test.describe("US3 — edit the selected block", () => {
  const select = (page: import("@playwright/test").Page, day: number, n = 0) =>
    page.locator(`#day-${day} .plan-block button`).nth(n).click();

  test("only the empty prompt shows without a selection", async ({ page }) => {
    await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 15 }]);
    await openPlanBoard(page);
    await expect(page.locator("#block-panel-empty")).toBeVisible();
    await expect(page.locator("#block-actions")).toHaveCount(0);
  });

  test("duration steps by 5 and stops at 5 and 120 (SC-006)", async ({ page }) => {
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 15 }]);
    await openPlanBoard(page);
    await select(page, 2);

    await stepper(page, "duration", "increase");
    await expect(page.locator("#block-duration")).toHaveValue("20");
    await expect(page.locator("#day-2-total")).toContainText("20 min");
    await expect(page.locator("#week-total")).toContainText("20");

    for (let i = 0; i < 3; i++) await stepper(page, "duration", "decrease");
    await expect(page.locator("#block-duration")).toHaveValue("5");
    await expect(page.locator("#block-duration-stepper-decrease")).toBeDisabled();
    await expect(page.locator("#block-duration-stepper-increase")).toBeFocused();

    for (let i = 0; i < 23; i++) await stepper(page, "duration", "increase");
    await expect(page.locator("#block-duration")).toHaveValue("120");
    await expect(page.locator("#block-duration-stepper-increase")).toBeDisabled();
  });

  test("tempos stop at 40 and 240 and persist independently after a reload", async ({ page }) => {
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 15, start_bpm: 41, target_bpm: 239 }]);
    await openPlanBoard(page);
    await select(page, 2);

    await stepper(page, "start-bpm", "decrease");
    await expect(page.locator("#block-start-bpm")).toHaveValue("40");
    await expect(page.locator("#block-start-bpm-stepper-decrease")).toBeDisabled();
    await stepper(page, "target-bpm", "increase");
    await expect(page.locator("#block-target-bpm")).toHaveValue("240");
    await expect(page.locator("#block-target-bpm-stepper-increase")).toBeDisabled();

    await page.locator("#block-start-bpm").fill("130");
    await page.locator("#block-target-bpm").fill("120");
    await page.locator("#block-target-bpm").blur();
    await expect(page.locator("#plan-save-indicator")).toContainText("Salvo");
    await page.reload();
    await select(page, 2);
    await expect(page.locator("#block-start-bpm")).toHaveValue("130");
    await expect(page.locator("#block-target-bpm")).toHaveValue("120");
  });
});
