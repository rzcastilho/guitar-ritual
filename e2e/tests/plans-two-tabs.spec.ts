import { test, expect } from "@playwright/test";
import { openPlans, seedPlan, signInFresh } from "../support/plans";

// US1 #4: activating different plans in two tabs leaves exactly one active plan.

test("two tabs activating different plans leave exactly one active", async ({ page, context }) => {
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

  await expect(page.locator("[id^='plans-active-tag-']")).toHaveCount(1);
  await page.reload();
  await expect(page.locator("#plans-list [id^='plans-active-tag-']")).toHaveCount(1);
  await other.reload();
  await expect(other.locator("#plans-list [id^='plans-active-tag-']")).toHaveCount(1);
});
