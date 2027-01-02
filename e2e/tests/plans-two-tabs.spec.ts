import { test, expect } from "@playwright/test";
import { openPlans, seedPlan, signInFresh } from "../support/plans";

// US2 #5: activating plans in two tabs at the same moment never leaves more than three active.

test("two tabs activating different plans keep both active", async ({ page, context }) => {
  await signInFresh(page);
  await seedPlan(page, [], { name: "Technique" });
  const repertoire = await seedPlan(page, [], { name: "Repertoire", active: false });
  const gig = await seedPlan(page, [], { name: "Gig", active: false });

  await openPlans(page);
  const other = await context.newPage();
  await openPlans(other);

  await Promise.all([
    page.locator(`#plans-activate-${repertoire}`).click(),
    other.locator(`#plans-activate-${gig}`).click(),
  ]);

  await page.reload();
  await expect(page.locator("#plans-list [id^='plans-active-tag-']")).toHaveCount(3);
  await other.reload();
  await expect(other.locator("#plans-list [id^='plans-active-tag-']")).toHaveCount(3);
});

test("two tabs racing for the last slot leave three active and one limit message", async ({ page, context }) => {
  await signInFresh(page);
  await seedPlan(page, [], { name: "One", active: true });
  await seedPlan(page, [], { name: "Two", active: true });
  const three = await seedPlan(page, [], { name: "Three", active: false });
  const four = await seedPlan(page, [], { name: "Four", active: false });

  await openPlans(page);
  const other = await context.newPage();
  await openPlans(other);

  await Promise.all([
    page.locator(`#plans-activate-${three}`).click(),
    other.locator(`#plans-activate-${four}`).click(),
  ]);

  await expect
    .poll(async () => (await page.locator("#active-plans-limit-notice").count()) + (await other.locator("#active-plans-limit-notice").count()))
    .toBe(1);
  await page.reload();
  await expect(page.locator("#plans-list [id^='plans-active-tag-']")).toHaveCount(3);
});
