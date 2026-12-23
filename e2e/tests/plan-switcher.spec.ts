import { test, expect } from "@playwright/test";
import { addFromLibrary, createExercise, drawnBlocks, seedPlan, signInFresh } from "../support/plans";
import { mainContentBox } from "../support/container";
import { expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// US1 (054): the Plan screen lists the active plans and switches between them (quickstart § 1).

async function openPlanById(page: import("@playwright/test").Page, id: string) {
  await page.goto(`/plan/${id}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#plan-heading")).toBeVisible();
}

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("choose the other plan, reload keeps it, Back returns through each plan", async ({ page }) => {
  const alpha = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 10 }], { name: "Alpha", active: true });
  const bravo = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Bravo", active: true });
  await openPlanById(page, alpha);

  await expect(page.locator("#plan-switcher")).toBeVisible();
  await expect(page.locator(`#plan-switcher-${alpha}`)).toHaveAttribute("aria-current", "page");
  await expect(page.locator(`#plan-switcher-${alpha} #plan-switcher-current`)).toBeVisible();
  await expect(page.locator(`#plan-switcher-${bravo}`)).not.toHaveAttribute("aria-current", /.*/);
  await expect(drawnBlocks(page)).toHaveCount(1);

  await page.locator(`#plan-switcher-${bravo}`).click();
  await expect(page).toHaveURL(new RegExp(`/plan/${bravo}$`));
  await expect(page.locator("#plan-heading")).toHaveText("Bravo");
  await expect(page.locator(`#plan-switcher-${bravo}`)).toHaveAttribute("aria-current", "page");
  await expect(drawnBlocks(page)).toHaveCount(2);

  await page.reload();
  await expect(page.locator("#plan-heading")).toHaveText("Bravo");
  await expect(drawnBlocks(page)).toHaveCount(2);

  await page.goBack();
  await expect(page).toHaveURL(new RegExp(`/plan/${alpha}$`));
  await expect(page.locator("#plan-heading")).toHaveText("Alpha");
  await expect(drawnBlocks(page)).toHaveCount(1);
});

test("unsaved changes: the leave dialog appears, Stay keeps the edit, Leave anyway switches", async ({
  page,
  context,
}) => {
  await createExercise(page, { name: "Escalas", duration: "15" });
  const alpha = await seedPlan(page, [], { name: "Alpha", active: true });
  const bravo = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 10 }], { name: "Bravo", active: true });
  await openPlanById(page, alpha);

  await context.setOffline(true);
  await addFromLibrary(page, "Escalas");
  await expect(page.locator(".plan-board [data-pending='true']").first()).toBeVisible();

  await page.locator(`#plan-switcher-${bravo}`).click();
  await expect(page.locator("#plan-leave-dialog")).toBeVisible();
  await expect(page).toHaveURL(new RegExp(`/plan/${alpha}$`));

  await page.locator("#plan-leave-stay").click();
  await expect(page.locator("#plan-leave-dialog")).toBeHidden();
  await expect(page).toHaveURL(new RegExp(`/plan/${alpha}$`));
  await expect(page.locator("#plan-heading")).toHaveText("Alpha");
  await expect(drawnBlocks(page)).toHaveCount(1);

  await page.locator(`#plan-switcher-${bravo}`).click();
  await expect(page.locator("#plan-leave-dialog")).toBeVisible();
  await context.setOffline(false);
  await page.locator("#plan-leave-discard").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${bravo}$`));
  await expect(page.locator("#plan-heading")).toHaveText("Bravo");
  await expect(drawnBlocks(page)).toHaveCount(2);
});

test("keyboard only: Tab to an entry and Enter switches plans", async ({ page }) => {
  const alpha = await seedPlan(page, [], { name: "Alpha", active: true });
  const bravo = await seedPlan(page, [], { name: "Bravo", active: true });
  await openPlanById(page, alpha);

  await page.locator("#plan-my-plans").focus();
  await page.keyboard.press("Tab");
  await expect(page.locator(`#plan-switcher-${alpha}`)).toBeFocused();
  await page.keyboard.press("Tab");
  await expect(page.locator(`#plan-switcher-${bravo}`)).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page).toHaveURL(new RegExp(`/plan/${bravo}$`));
  await expect(page.locator("#plan-heading")).toHaveText("Bravo");
});

test("no switcher with one active plan", async ({ page }) => {
  const alpha = await seedPlan(page, [], { name: "Alpha", active: true });
  await seedPlan(page, [], { name: "Bravo", active: false });
  await openPlanById(page, alpha);
  await expect(page.locator("#plan-switcher")).toHaveCount(0);
});

for (const width of [320, 1440]) {
  test(`the switcher fits and its chips are large enough at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    const alpha = await seedPlan(page, [], { name: "Alpha", active: true });
    await seedPlan(page, [], { name: "Bravo", active: true });
    await openPlanById(page, alpha);
    await expect(page.locator("#plan-switcher")).toBeVisible();

    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);

    const main = await mainContentBox(page);
    const box = await page.locator("#plan-switcher").boundingBox();
    if (!box) throw new Error("switcher not visible");
    expect(box.x).toBeGreaterThanOrEqual(main.left - 1);
    expect(box.x + box.width).toBeLessThanOrEqual(main.left + main.width + 1);
  });
}
