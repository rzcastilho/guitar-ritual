import { test, expect } from "@playwright/test";
import { deactivatePlan, openPlans, plansRow, seedPlan, selectPlan, signInFresh } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";

// US2 (053): activate and deactivate each plan on its own, up to three, from "Meus planos" and
// from the plan header.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("activate three plans, the fourth is refused, deactivate one and activate the fourth", async ({ page }) => {
  await seedPlan(page, [], { name: "Alpha", active: false });
  await seedPlan(page, [], { name: "Bravo", active: false });
  await seedPlan(page, [], { name: "Charlie", active: false });
  await seedPlan(page, [], { name: "Delta", active: false });
  await openPlans(page);

  for (const name of ["Alpha", "Bravo", "Charlie"]) {
    await plansRow(page, name).locator("button[id^='plans-activate-']").click();
    await expect(plansRow(page, name).locator("[id^='plans-active-tag-']")).toBeVisible();
  }
  await expect(page.locator("#plans-list [id^='plans-active-tag-']")).toHaveCount(3);

  await plansRow(page, "Delta").locator("button[id^='plans-activate-']").click();
  await expect(page.locator("#active-plans-limit-notice")).toBeVisible();
  await expect(plansRow(page, "Delta").locator("[id^='plans-active-tag-']")).toHaveCount(0);
  await expect(page.locator("#plans-list [id^='plans-active-tag-']")).toHaveCount(3);

  await deactivatePlan(page, "Alpha");
  await plansRow(page, "Delta").locator("button[id^='plans-activate-']").click();
  await expect(plansRow(page, "Delta").locator("[id^='plans-active-tag-']")).toBeVisible();
  await expect(plansRow(page, "Alpha").locator("[id^='plans-active-tag-']")).toHaveCount(0);
  await expect(page.locator("#plans-list [id^='plans-active-tag-']")).toHaveCount(3);
});

test("the plan header activates and deactivates the open plan", async ({ page }) => {
  await seedPlan(page, [], { name: "Alpha" });
  await seedPlan(page, [], { name: "Bravo", active: false });
  await openPlans(page);
  await selectPlan(page, "Bravo");

  await expect(page.locator("#plan-active-state")).toHaveAttribute("data-active", "false");
  await page.locator("#plan-activate").click();
  await expect(page.locator("#plan-active-state")).toHaveAttribute("data-active", "true");
  await expect(page.locator("#plan-deactivate")).toBeVisible();

  await page.locator("#plan-deactivate").click();
  await expect(page.locator("#plan-active-state")).toHaveAttribute("data-active", "false");
  await expect(page.locator("#plan-activate")).toBeVisible();
});

test("the controls work by keyboard and have accessible names", async ({ page }) => {
  const alpha = await seedPlan(page, [], { name: "Alpha", active: false });
  await openPlans(page);

  const activate = page.locator(`#plans-activate-${alpha}`);
  await expect(activate).toHaveAttribute("aria-label", /Alpha/);
  await activate.focus();
  await page.keyboard.press("Enter");
  const deactivate = page.locator(`#plans-deactivate-${alpha}`);
  await expect(deactivate).toBeVisible();
  await expect(deactivate).toHaveAttribute("aria-label", /Alpha/);
  await deactivate.focus();
  await page.keyboard.press("Space");
  await expect(page.locator(`#plans-activate-${alpha}`)).toBeVisible();
});

for (const width of [320, 1440]) {
  test(`the row controls fit and are large enough at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await seedPlan(page, [], { name: "Alpha" });
    await seedPlan(page, [], { name: "Bravo", active: false });
    await openPlans(page);

    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
    );
    expect(overflow).toBeLessThanOrEqual(0);
    await expectTargetsLargeEnough(page);
  });
}
