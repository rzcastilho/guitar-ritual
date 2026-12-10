import { test, expect } from "@playwright/test";
import { addFromLibrary, createExercise, openPlan, seedPlan, signInFresh } from "../support/plans";

// FR-014: switching plans with an unsaved change asks first; the change never lands in the other plan.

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

test("selecting another plan with an unsaved change shows the dialog; Stay keeps everything", async ({
  page,
}) => {
  const current = await heading(page).textContent();
  await page.locator("#plan-items li", { hasText: current === "Technique" ? "Repertoire" : "Technique" })
    .locator("a[id^='plan-select-']")
    .click();

  await expect(page.locator("#plan-leave-dialog")).toBeVisible();
  await page.locator("#plan-leave-stay").click();
  await expect(page.locator("#plan-leave-dialog")).toBeHidden();
  await expect(heading(page)).toHaveText(current ?? "");
  await expect(page.locator(".plan-board [data-pending='true']").first()).toBeVisible();
});

test("Leave anyway switches plans and the change never lands in the other plan", async ({ page, context }) => {
  const current = (await heading(page).textContent()) ?? "";
  const other = current === "Technique" ? "Repertoire" : "Technique";
  await page.locator("#plan-items li", { hasText: other }).locator("a[id^='plan-select-']").click();

  await expect(page.locator("#plan-leave-dialog")).toBeVisible();
  await page.locator("#plan-leave-discard").click();
  await context.setOffline(false);

  await expect(heading(page)).toHaveText(other);
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(0);
  await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);

  await page.reload();
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(0);
});
