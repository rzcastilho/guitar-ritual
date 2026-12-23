import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import { openPlans } from "../support/plans";
import { mainContentBox } from "../support/container";
import { expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// US2 (054): Practice groups follow the saved plan order; a link leads to "Meus planos".

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

test("groups follow the saved order, the link opens Meus planos, reopening shows the new order", async ({
  page,
}) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }], { name: "Alpha", active: true });
  const zeta = await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }], { name: "Zeta", active: true });
  await openPractice(page);

  const headings = page.locator("#practice-blocks section.practice-plan-group h3");
  await expect(headings.nth(0)).toHaveText("Alpha");

  await page.locator("#practice-plan-order-link").click();
  await expect(page).toHaveURL(/\/plans$/);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator(`#plans-move-up-${zeta}`).click();
  await expect(page.locator("#plans-announcer")).toContainText("Zeta");

  await openPractice(page);
  await expect(headings.nth(0)).toHaveText("Zeta");
  await expect(headings.nth(1)).toHaveText("Alpha");
});

test("an open Practice tab is not re-sorted after a move in another tab", async ({ page, context }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }], { name: "Alpha", active: true });
  const zeta = await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }], { name: "Zeta", active: true });
  await openPractice(page);
  const headings = page.locator("#practice-blocks section.practice-plan-group h3");
  await expect(headings.nth(0)).toHaveText("Alpha");

  const other = await context.newPage();
  await openPlans(other);
  await other.locator(`#plans-move-up-${zeta}`).click();
  await expect(other.locator("#plans-announcer")).toContainText("Zeta");

  await expect(headings.nth(0)).toHaveText("Alpha");
  await openPractice(page);
  await expect(headings.nth(0)).toHaveText("Zeta");
});

for (const width of [320, 1440]) {
  test(`the order link fits and is large enough at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }], { name: "Alpha", active: true });
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }], { name: "Zeta", active: true });
    await openPractice(page);
    await expect(page.locator("#practice-plan-order-link")).toBeVisible();

    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);

    const main = await mainContentBox(page);
    const box = await page.locator("#practice-plan-order-link").boundingBox();
    if (!box) throw new Error("link not visible");
    expect(box.x).toBeGreaterThanOrEqual(main.left - 1);
    expect(box.x + box.width).toBeLessThanOrEqual(main.left + main.width + 1);
  });
}
