import { test, expect } from "@playwright/test";
import { addFromLibrary, createExercise, openPlan, seedPlan, selectPlan, signInFresh } from "../support/plans";

// FR-014: going to "Meus planos" with an unsaved change asks first; the change never lands in
// another plan.

test.beforeEach(async ({ page, context }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Escalas", duration: "15" });
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });
  await openPlan(page);
  await expect(page.locator("#day-1")).toBeVisible();
  await context.setOffline(true);
  await addFromLibrary(page, "Escalas");
  await expect(page.locator(".plan-board [data-pending='true']").first()).toBeVisible();
});

const heading = (page: import("@playwright/test").Page) => page.locator("#plan-heading");

test("My plans with an unsaved change shows the dialog; Stay keeps everything", async ({ page }) => {
  const current = await heading(page).textContent();
  await page.locator("#plan-my-plans").click();

  await expect(page.locator("#plan-leave-dialog")).toBeVisible();
  await expect(page).toHaveURL(/\/plan(\/|$)/);
  await page.locator("#plan-leave-stay").click();
  await expect(page.locator("#plan-leave-dialog")).toBeHidden();
  await expect(heading(page)).toHaveText(current ?? "");
  await expect(page.locator(".plan-board [data-pending='true']").first()).toBeVisible();
});

test("Leave anyway goes to Meus planos and the change never lands in the other plan", async ({ page, context }) => {
  const current = (await heading(page).textContent()) ?? "";
  const other = current === "Technique" ? "Repertoire" : "Technique";
  await page.locator("#plan-my-plans").click();

  await expect(page.locator("#plan-leave-dialog")).toBeVisible();
  await context.setOffline(false);
  await page.locator("#plan-leave-discard").click();

  await expect(page).toHaveURL(/\/plans$/);
  await expect(page.locator("#plans-heading")).toBeVisible();

  await selectPlan(page, other);
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(0);
  await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);

  await page.reload();
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(0);
});
