import { test, expect } from "@playwright/test";
import { createExercise, fillExercise, signInFresh } from "../support/exercises";
import { addFromLibrary, drawnBlocks, failNextChange, openPlan } from "../support/plans";
import { TUESDAY_NOON, failNextFact, openPractice, seedPlan } from "../support/practice";
import { expectIndicator } from "../support/states";

// US1: Saving… / Saved (3 s) / Not saved + Try again on the plan, exercise editor and tempo log.

test.use({ timezoneId: "America/Sao_Paulo" });

async function failNextSave(page: import("@playwright/test").Page) {
  const csrf = await page.locator("meta[name='csrf-token']").getAttribute("content");
  const response = await page.request.post("/__test__/exercises/fail-next-save", {
    form: { _csrf_token: csrf ?? "" },
  });
  expect(response.status()).toBeLessThan(300);
}

test.describe("plan", () => {
  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
    await createExercise(page, { name: "Escalas", duration: "15" });
    await openPlan(page);
    await page.locator("#create-plan").click();
    await expect(page.locator("#day-1")).toBeVisible();
    await page.locator("#day-3-select").click();
  });

  test("Saved appears after a change and is gone after 3 s", async ({ page }) => {
    await addFromLibrary(page, "Escalas");
    await expectIndicator(page, "#plan-save-indicator", "saved");
    await page.clock.runFor(3100);
    await expect(page.locator("#plan-save-indicator [data-state]")).toHaveCount(0);
  });

  test("a failed change keeps the block, shows Not saved, and Try again ends in Saved", async ({ page }) => {
    await failNextChange(page);
    await addFromLibrary(page, "Escalas");
    await expect(drawnBlocks(page)).toHaveCount(1);
    await expectIndicator(page, "#plan-save-indicator", "not_saved");

    await page.locator("#plan-save-retry").click();
    await expectIndicator(page, "#plan-save-indicator", "saved");
    await expect(drawnBlocks(page)).toHaveCount(1);
  });

  test("an offline edit never shows Not saved; reconnecting saves it", async ({ page, context }) => {
    await context.setOffline(true);
    await addFromLibrary(page, "Escalas");
    await expect(drawnBlocks(page)).toHaveCount(1);
    await page.clock.runFor(11_000);
    await expect(page.locator("#plan-save-indicator [data-state='not-saved']")).toHaveCount(0);

    await context.setOffline(false);
    await expectIndicator(page, "#plan-save-indicator", "saved");
  });
});

test.describe("exercise editor", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await createExercise(page, { name: "Spider walk" });
  });

  test("offline Save shows Not saved and Try again after reconnecting shows Saved", async ({ page, context }) => {
    await fillExercise(page, { name: "Typed offline" });
    await context.setOffline(true);
    await page.locator("#save-exercise").click();
    await expectIndicator(page, "#exercise-save-indicator", "not_saved");
    await expect(page.locator("#exercise_name")).toHaveValue("Typed offline");

    await context.setOffline(false);
    await expect(page.locator(".phx-connected")).toBeVisible();
    await page.locator("#exercise-save-retry").click();
    await expectIndicator(page, "#exercise-save-indicator", "saved");
  });

  test("a failed save keeps the values; Try again saves", async ({ page }) => {
    await fillExercise(page, { name: "Spider walk 2", instructions: "Slowly" });
    await failNextSave(page);
    await page.locator("#save-exercise").click();
    await expectIndicator(page, "#exercise-save-indicator", "not_saved");
    await expect(page.locator("#exercise_name")).toHaveValue("Spider walk 2");
    await expect(page.locator("#exercise_instructions")).toHaveValue("Slowly");

    await page.locator("#exercise-save-retry").click();
    await expectIndicator(page, "#exercise-save-indicator", "saved");
  });
});

test.describe("tempo log", () => {
  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 80, target_bpm: 120 }]);
  });

  test("a failed fact shows Not saved on the tempo log and Try again ends in Saved", async ({ page }) => {
    await openPractice(page);
    await failNextFact(page);
    await page.locator("#tempo-log-add").click();
    await page.clock.runFor(1100);
    await expectIndicator(page, "#tempo-log-save-indicator", "not_saved");

    await page.locator("#tempo-log-save-retry").click();
    await expectIndicator(page, "#tempo-log-save-indicator", "saved");
  });
});
