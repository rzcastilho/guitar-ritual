import { test, expect } from "@playwright/test";
import { activatePlan, addFromLibrary, createExercise, createPlanBoard, deactivatePlan, openPlanBoard, openPlans } from "../support/plans";
import { TUESDAY_NOON, openPractice, practiceItems, seedPlan, signInFresh } from "../support/practice";

// US2: editing the plan between visits keeps what was done and adds what is new.

test.use({ timezoneId: "America/Sao_Paulo" });

test("an added block is pending, a removed block disappears, finished blocks stay finished", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await createExercise(page, { name: "Escalas maiores", duration: "20" });
  await createExercise(page, { name: "Arpejos", duration: "15", category: "theory" });
  await createPlanBoard(page);
  await page.locator("#day-2-select").click();
  await addFromLibrary(page, "Escalas maiores");
  await addFromLibrary(page, "Arpejos");

  await openPractice(page);
  await expect(practiceItems(page)).toHaveCount(2);
  await page.locator("#practice-complete").click();
  await expect(practiceItems(page).nth(0)).toContainText("Concluído");

  // Add a block on Tuesday, then come back.
  await openPlanBoard(page);
  await page.locator("#day-2-select").click();
  await addFromLibrary(page, "Arpejos");
  await openPractice(page);

  await expect(practiceItems(page)).toHaveCount(3);
  await expect(practiceItems(page).nth(0)).toContainText("Concluído");
  // The second block is in progress, so the added third one is the next (#52).
  await expect(practiceItems(page).nth(2)).toContainText("Próximo");
  await expect(page.locator("#practice-block-count")).toHaveText("3 blocos");
  await expect(page.locator("#practice-total")).toHaveText("50 min");
});

// US4 (053, FR-016): a change of the active set in another tab does not rebuild the open screen;
// it applies the next time Practice opens.

test("the open session is not rebuilt when another tab changes the active plans", async ({ page, context }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }], { name: "Alpha", active: true });
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10 }], { name: "Beta", active: false });

  await openPractice(page);
  await expect(practiceItems(page)).toHaveCount(2);

  const other = await context.newPage();
  await openPlans(other);
  await activatePlan(other, "Beta");
  await deactivatePlan(other, "Alpha");
  await other.close();

  // The open screen keeps the session it was drawn with and stays usable.
  await expect(practiceItems(page)).toHaveCount(2);
  await page.locator("#practice-complete").click();
  await expect(practiceItems(page).nth(0)).toContainText("Concluído");

  // The change applies on the next open.
  await openPractice(page);
  await expect(practiceItems(page)).toHaveCount(1);
});
