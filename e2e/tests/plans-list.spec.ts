import { test, expect } from "@playwright/test";
import { activatePlan, openPlan, seedPlan, selectPlan, signInFresh } from "../support/plans";

// US1 #1–#3, #5, #7, #8: list, active badge, select without activating, reload.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("#1 the list marks the active plan with text and shows its week", async ({ page }) => {
  const technique = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  const repertoire = await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlan(page);
  await expect(page.locator("#plan-items li")).toHaveCount(2);
  await expect(page.locator(`#plan-active-badge-${technique}`)).toHaveText("Ativo");
  await expect(page.locator(`#plan-active-badge-${repertoire}`)).toHaveCount(0);
  await expect(page.locator(`#plan-select-${technique}`)).toHaveAttribute("aria-current", "page");
  await expect(page.locator("#plan-heading")).toHaveText("Technique");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(2);
});

test("#3 selecting another plan shows its week and leaves the active plan alone", async ({ page }) => {
  const technique = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  await seedPlan(page, [{ day: 3, count: 1, duration_minutes: 5 }], { name: "Repertoire", active: false });

  await openPlan(page);
  await selectPlan(page, "Repertoire");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(1);
  await expect(page.locator(`#plan-active-badge-${technique}`)).toBeVisible();
  await expect(page.locator("#plan-active-state")).toContainText("Não ativo");
});

test("#7 the header offers Make active and Practice today names the active plan", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlan(page);
  await selectPlan(page, "Repertoire");
  await expect(page.locator("#plan-make-active")).toBeVisible();
  await expect(page.locator("#practice-today")).toContainText("Technique");

  await page.locator("#plan-make-active").click();
  await expect(page.locator("#plan-make-active")).toHaveCount(0);
  await expect(page.locator("#plan-active-state")).toContainText("Plano ativo");
});

test("#2 Make active in the list moves the badge", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlan(page);
  await activatePlan(page, "Repertoire");
  await expect(page.locator("#plan-items li", { hasText: "Technique" }).locator("[id^='plan-active-badge-']")).toHaveCount(0);
});

test("#8 a reload keeps the selected plan", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  const repertoire = await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlan(page);
  await selectPlan(page, "Repertoire");
  await page.reload();
  await expect(page.locator("#plan-heading")).toHaveText("Repertoire");
  await expect(page.locator(`#plan-select-${repertoire}`)).toHaveAttribute("aria-current", "page");
});

test("#5 a single legacy plan is listed as active", async ({ page }) => {
  const only = await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }]);
  await openPlan(page);
  await expect(page.locator("#plan-items li")).toHaveCount(1);
  await expect(page.locator(`#plan-active-badge-${only}`)).toBeVisible();
});

test("with no active plan Practice asks to choose one and the link opens the list", async ({ page }) => {
  await seedPlan(page, [], { name: "Idle", active: false });

  await page.goto("/practice");
  await expect(page.locator("#practice-no-active-plan")).toBeVisible();
  await page.locator("#practice-choose-plan").click();
  await expect(page).toHaveURL(/\/plan#plan-list$/);
  await expect(page.locator("#plan-no-active-notice")).toBeVisible();
  await activatePlan(page, "Idle");
  await expect(page.locator("#plan-no-active-notice")).toHaveCount(0);
});
