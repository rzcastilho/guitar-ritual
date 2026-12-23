import { test, expect } from "@playwright/test";
import { activatePlan, openPlan, openPlans, plansRow, seedPlan, selectPlan, signInFresh } from "../support/plans";

// US1 #1–#3, #5, #7, #8: list, active tag, open without activating, reload.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("#1 the list marks the active plan with text and summarises each plan", async ({ page }) => {
  const technique = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  const repertoire = await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlans(page);
  await expect(page.locator("#plans-list > li")).toHaveCount(2);
  await expect(page.locator(`#plans-active-tag-${technique}`)).toHaveText("Ativo");
  await expect(page.locator(`#plans-active-tag-${repertoire}`)).toHaveCount(0);
  await expect(page.locator(`#plans-${technique}`)).toHaveAttribute("data-active", "true");
  await expect(page.locator(`#plans-summary-${technique}`)).toBeVisible();
  await expect(page.locator(`#plans-activate-${technique}`)).toHaveCount(0);
  await expect(page.locator(`#plans-activate-${repertoire}`)).toBeVisible();

  await page.locator(`#plans-open-${technique}`).click();
  await expect(page.locator("#plan-heading")).toHaveText("Technique");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(2);
});

test("#3 opening another plan shows its week and leaves the active plan alone", async ({ page }) => {
  const technique = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Technique" });
  await seedPlan(page, [{ day: 3, count: 1, duration_minutes: 5 }], { name: "Repertoire", active: false });

  await openPlans(page);
  await selectPlan(page, "Repertoire");
  await expect(page.locator(".plan-board .plan-block")).toHaveCount(1);

  await page.locator("#plan-my-plans").click();
  await expect(page).toHaveURL(/\/plans$/);
  await expect(page.locator(`#plans-active-tag-${technique}`)).toBeVisible();
  await expect(page.locator("[id^='plans-active-tag-']")).toHaveCount(1);
});

test("#7 Activate is offered only on inactive rows and Practice today names the active plan", async ({
  page,
}) => {
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlans(page);
  await selectPlan(page, "Repertoire");
  await expect(page.locator("#practice-today")).toContainText("Technique");

  await page.locator("#plan-my-plans").click();
  await expect(plansRow(page, "Repertoire").locator("button[id^='plans-activate-']")).toBeVisible();
  await plansRow(page, "Repertoire").locator("button[id^='plans-activate-']").click();
  await expect(plansRow(page, "Repertoire").locator("button[id^='plans-activate-']")).toHaveCount(0);
  await expect(plansRow(page, "Repertoire").locator("[id^='plans-active-tag-']")).toBeVisible();
});

test("#2 Activate in the list adds a tag and keeps the other plan active", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlans(page);
  await activatePlan(page, "Repertoire");
  await expect(plansRow(page, "Technique").locator("[id^='plans-active-tag-']")).toHaveCount(1);
  await expect(page.locator("[id^='plans-active-tag-']")).toHaveCount(2);
});

test("#8 a reload keeps the opened plan", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  await seedPlan(page, [], { name: "Repertoire", active: false });

  await openPlans(page);
  await selectPlan(page, "Repertoire");
  await page.reload();
  await expect(page.locator("#plan-heading")).toHaveText("Repertoire");
});

test("#5 a single legacy plan is listed as active", async ({ page }) => {
  const only = await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }]);
  await openPlans(page);
  await expect(page.locator("#plans-list > li")).toHaveCount(1);
  await expect(page.locator(`#plans-active-tag-${only}`)).toBeVisible();
});

test("the Plan screen links to Meus planos", async ({ page }) => {
  await seedPlan(page, [], { name: "Technique" });
  await openPlan(page);
  await expect(page.locator("#plan-my-plans")).toHaveAttribute("href", "/plans");
  await page.locator("#plan-my-plans").click();
  await expect(page).toHaveURL(/\/plans$/);
  await expect(page.locator("#plans-heading")).toBeVisible();
});

test("with no active plan Practice asks to choose one and the link opens the list", async ({ page }) => {
  await seedPlan(page, [], { name: "Idle", active: false });

  await page.goto("/practice");
  await expect(page.locator("#practice-no-active-plan")).toBeVisible();
  await page.locator("#practice-choose-plan").click();
  await expect(page).toHaveURL(/\/plans$/);
  await expect(page.locator("#plans-no-active-notice")).toBeVisible();
  await activatePlan(page, "Idle");
  await expect(page.locator("#plans-no-active-notice")).toHaveCount(0);
});
