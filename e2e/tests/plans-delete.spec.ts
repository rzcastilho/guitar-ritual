import { test, expect } from "@playwright/test";
import { openPlan, seedPlan, selectPlan, signInFresh } from "../support/plans";

// US4 #1, #2, #4–#6: delete after a confirmation naming the plan; nothing is activated for the user.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("#1 the confirmation names the plan and cancel changes nothing", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlan(page);
  await page.locator("#plan-delete").click();
  await expect(page.locator("#plan-delete-dialog")).toBeVisible();
  await expect(page.locator("#plan-delete-dialog")).toContainText("Technique");
  await expect(page.locator("#plan-delete-active-note")).toBeVisible();

  await page.locator("#plan-delete-cancel").click();
  await expect(page.locator("#plan-delete-dialog")).toBeHidden();
  await expect(page.locator("#plan-items li")).toHaveCount(2);
  await expect(page.locator("#plan-delete")).toBeFocused();
});

test("#2 deleting the active plan activates none and shows the notice", async ({ page }) => {
  await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 10 }], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlan(page);
  await page.locator("#plan-delete").click();
  await page.locator("#plan-delete-confirm").click();

  await expect(page.locator("#plan-items li")).toHaveCount(1);
  await expect(page.locator("#plan-items")).not.toContainText("Technique");
  await expect(page.locator("#plan-no-active-notice")).toBeVisible();
  await expect(page.locator("[id^='plan-active-badge-']")).toHaveCount(0);
  await expect(page.locator("#plan-action-status")).toBeVisible();
});

test("#3 Practice leads to the choice when no plan is active", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlan(page);
  await page.locator("#plan-delete").click();
  await page.locator("#plan-delete-confirm").click();
  await expect(page.locator("#plan-no-active-notice")).toBeVisible();

  await page.goto("/practice");
  await expect(page.locator("#practice-no-active-plan")).toBeVisible();
  await page.locator("#practice-choose-plan").click();
  await expect(page.locator("#plan-list")).toBeVisible();
});

test("#4 deleting a plan that is not active leaves the active one alone", async ({ page }) => {
  const technique = await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlan(page);
  await selectPlan(page, "Repertoire");
  await expect(page.locator("#plan-delete-active-note")).toHaveCount(0);
  await page.locator("#plan-delete").click();
  await expect(page.locator("#plan-delete-active-note")).toBeHidden();
  await page.locator("#plan-delete-confirm").click();

  await expect(page.locator("#plan-items li")).toHaveCount(1);
  await expect(page.locator(`#plan-active-badge-${technique}`)).toBeVisible();
  await expect(page.locator("#plan-heading")).toHaveText("Technique");
  await expect(page.locator("#plan-no-active-notice")).toHaveCount(0);
});

test("#5 deleting the last plan returns to the empty state", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });

  await openPlan(page);
  await page.locator("#plan-delete").click();
  await page.locator("#plan-delete-confirm").click();

  await expect(page.locator("#plan-empty")).toBeVisible();
  await expect(page.locator("#create-plan")).toBeVisible();
});

test("#6 a plan deleted in another tab follows the not-found flow", async ({ page, context }) => {
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlan(page);
  await selectPlan(page, "Repertoire");
  const other = await context.newPage();
  await openPlan(other);
  await selectPlan(other, "Repertoire");
  await other.locator("#plan-delete").click();
  await other.locator("#plan-delete-confirm").click();
  await expect(other.locator("#plan-items li")).toHaveCount(1);

  await page.locator("#plan-delete").click();
  await page.locator("#plan-delete-confirm").click();
  await expect(page.locator("#flash-error")).toBeVisible();
  await expect(page.locator("#plan-items li")).toHaveCount(1);
  await expect(page.locator("#plan-heading")).toHaveText("Technique");
});
