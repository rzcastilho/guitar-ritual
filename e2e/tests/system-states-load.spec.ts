import { test, expect, type Page } from "@playwright/test";
import { createExercise, openList, signInFresh } from "../support/exercises";
import { createPlanBoard } from "../support/plans";
import { TUESDAY_NOON, seedPlan } from "../support/practice";
import { delayNextLoad, failNextLoad } from "../support/states";

// US3: a delayed skeleton and a never-empty failure block with "Try again" on the exercise list,
// the plan and the practice session (contracts/ui-states.md §§ 1–2).
//
// A load fault is keyed by user id when a session exists (it is global only when armed without a
// session, which no spec does), so each test arms one immediately before the load it observes.

test.use({ timezoneId: "America/Sao_Paulo" });

/** Counts every skeleton ever attached to the page, so "never shown" can be asserted. */
async function countSkeletons(page: Page) {
  await page.evaluate(() => {
    const w = window as unknown as { __skeletons: number };
    w.__skeletons = 0;
    new MutationObserver((records) => {
      for (const record of records) {
        for (const node of Array.from(record.addedNodes)) {
          if (node instanceof Element && (node.matches("[data-skeleton]") || node.querySelector("[data-skeleton]"))) {
            w.__skeletons += 1;
          }
        }
      }
    }).observe(document.body, { childList: true, subtree: true });
  });
}

const skeletons = (page: Page) =>
  page.evaluate(() => (window as unknown as { __skeletons: number }).__skeletons);

// This project runs after the template and gallery ones, whose team templates are listed for
// everyone: only the signed-in user's own rows are checked.
const ownRowNames = (page: Page) => page.locator("#exercises li[data-origin=own] .exercise-row-name");

test.describe("exercise list", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await createExercise(page, { name: "Escalas" });
    await openList(page);
  });

  test("a slow filter shows the skeleton in a busy region, then the rows", async ({ page }) => {
    await delayNextLoad(page, "exercises", 1000);
    await page.locator("#exercise-search").fill("esc");

    const region = page.locator("#exercises-region");
    await expect(region).toHaveAttribute("aria-busy", "true");
    await expect(region.locator("[data-skeleton]")).toBeVisible();
    await expect(page.locator("#top-bar")).toBeVisible();

    await expect(region.locator("[data-skeleton]")).toHaveCount(0, { timeout: 5000 });
    await expect(region).not.toHaveAttribute("aria-busy", "true");
    await expect(ownRowNames(page)).toHaveText("Escalas");
  });

  test("a fast filter never attaches the skeleton", async ({ page }) => {
    await countSkeletons(page);
    await delayNextLoad(page, "exercises", 100);
    await page.locator("#exercise-search").fill("esc");
    await expect(ownRowNames(page)).toHaveText("Escalas");
    await page.waitForTimeout(500);
    expect(await skeletons(page)).toBe(0);
  });

  test("a failed load shows the sentence and Try again brings the list back", async ({ page }) => {
    await failNextLoad(page, "exercises");
    await page.locator("#exercise-search").fill("esc");

    await expect(page.locator("#exercises-load-failed")).toBeVisible();
    await expect(page.locator("#top-bar")).toBeVisible();
    await page.locator("#exercises-load-retry").click();

    await expect(page.locator("#exercises-load-failed")).toHaveCount(0);
    await expect(ownRowNames(page)).toHaveText("Escalas");
  });

  test("no reply within 10 s shows the failure block", async ({ page }) => {
    test.setTimeout(60_000);
    await delayNextLoad(page, "exercises", 15000);
    await page.locator("#exercise-search").fill("esc");
    await expect(page.locator("#exercises-load-failed")).toBeVisible({ timeout: 14_000 });
  });
});

test("the first visit of the exercise list shows no skeleton", async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Escalas" });
  await page.addInitScript(() => {
    (window as unknown as { __skeletons: number }).__skeletons = 0;
    new MutationObserver((records) => {
      for (const record of records) {
        for (const node of Array.from(record.addedNodes)) {
          if (node instanceof Element && node.querySelector("[data-skeleton]")) {
            (window as unknown as { __skeletons: number }).__skeletons += 1;
          }
        }
      }
    }).observe(document, { childList: true, subtree: true });
  });
  await openList(page);
  await expect(ownRowNames(page)).toHaveText("Escalas");
  expect(await skeletons(page)).toBe(0);
});

test.describe("plan", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await createPlanBoard(page);
  });

  test("a slow load shows the skeleton and a failed load shows Try again", async ({ page }) => {
    await delayNextLoad(page, "plan", 1000);
    await page.reload();
    await expect(page.locator(".plan-board [data-skeleton]")).toBeVisible();
    await expect(page.locator(".plan-board")).toHaveAttribute("aria-busy", "true");
    await expect(page.locator("#day-1")).toBeVisible({ timeout: 5000 });

    await failNextLoad(page, "plan");
    await page.reload();
    await expect(page.locator("#plan-load-failed")).toBeVisible();
    await page.locator("#plan-load-retry").click();
    await expect(page.locator("#day-1")).toBeVisible();
    await expect(page.locator("#plan-load-failed")).toHaveCount(0);
  });
});

test.describe("practice session", () => {
  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
    await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }]);
  });

  test("a slow load shows the card skeleton, then the session", async ({ page }) => {
    await delayNextLoad(page, "practice", 1000);
    await page.goto("/practice");
    await expect(page.locator("#practice-engine [data-skeleton]")).toBeVisible();
    await expect(page.locator("#practice-engine")).toHaveAttribute("aria-busy", "true");
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session", { timeout: 5000 });
  });

  test("a failed load shows Try again, which loads now instead of waiting for the back-off", async ({ page }) => {
    await failNextLoad(page, "practice");
    await page.goto("/practice");
    await expect(page.locator("#practice-load-failed")).toBeVisible();
    await page.locator("#practice-load-retry").click();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
    await expect(page.locator("#practice-load-failed")).toHaveCount(0);
  });
});
