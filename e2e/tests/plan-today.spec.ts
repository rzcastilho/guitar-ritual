import { test, expect } from "@playwright/test";
import { openPlan, openPlans, seedPlan, signInFresh } from "../support/plans";

// US1: "today" follows the browser's time zone (R-07).

test.describe("São Paulo", () => {
  test.use({ timezoneId: "America/Sao_Paulo" });

  test("01:00 UTC is still Monday and is marked and selected", async ({ page }) => {
    await page.clock.install({ time: new Date("2026-12-08T01:00:00Z") });
    await signInFresh(page);
    await seedPlan(page);

    await openPlan(page);
    await expect(page.locator("#day-1-select")).toHaveAttribute("aria-current", "date");
    await expect(page.locator("#day-1-select")).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator("#day-1-select")).toContainText("· hoje");
    await expect(page.locator("#day-2-select")).not.toHaveAttribute("aria-current", "date");
  });
});

test.describe("elsewhere", () => {
  test.use({ timezoneId: "Pacific/Auckland" });

  test("the same instant is already Tuesday in Auckland", async ({ page }) => {
    await page.clock.install({ time: new Date("2026-12-08T01:00:00Z") });
    await signInFresh(page);
    await seedPlan(page);

    await openPlan(page);
    await expect(page.locator("#day-2-select")).toHaveAttribute("aria-current", "date");
    await expect(page.locator("#day-2-select")).toHaveAttribute("aria-pressed", "true");
  });
});

test("an unknown zone falls back to São Paulo", async ({ page }) => {
  await page.addInitScript(() => {
    const original = Intl.DateTimeFormat.prototype.resolvedOptions;
    Intl.DateTimeFormat.prototype.resolvedOptions = function () {
      return { ...original.call(this), timeZone: "Not/AZone" };
    };
  });
  await page.clock.install({ time: new Date("2026-12-08T01:00:00Z") });
  await signInFresh(page);
  await seedPlan(page);

  await openPlan(page);
  await expect(page.locator("#day-1-select")).toHaveAttribute("aria-current", "date");
  await expect(page.locator("#day-1-select")).toHaveAttribute("aria-pressed", "true");
});

// 053 US5: the "Practice today" header counts the active plans.
test("the header reads right with 0, 1 and 2 active plans", async ({ page }) => {
  await signInFresh(page);
  const alpha = await seedPlan(page, [], { name: "Alpha", active: false });
  const bravo = await seedPlan(page, [], { name: "Bravo", active: false });

  await page.goto(`/plan/${alpha}`);
  await expect(page.locator("#practice-today")).toContainText("Praticar hoje: escolha um plano ativo");

  await openPlans(page);
  await page.locator(`#plans-activate-${alpha}`).click();
  await expect(page.locator(`#plans-active-tag-${alpha}`)).toBeVisible();
  await page.goto(`/plan/${bravo}`);
  await expect(page.locator("#practice-today")).toContainText("Alpha");

  await page.goto("/plans");
  await page.locator(`#plans-activate-${bravo}`).click();
  await expect(page.locator(`#plans-active-tag-${bravo}`)).toBeVisible();
  await page.goto(`/plan/${bravo}`);
  await expect(page.locator("#practice-today")).toHaveText(/Praticar hoje: 2 planos ativos/);
  await expect(page.locator("#practice-today")).toHaveAttribute("href", "/practice");
});
