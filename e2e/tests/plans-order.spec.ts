import { test, expect } from "@playwright/test";
import {
  activatePlan,
  deactivatePlan,
  deletePlanTwice,
  openPlans,
  seedPlan,
  signInFresh,
} from "../support/plans";
import { mainContentBox } from "../support/container";
import { expectNoPageHScroll } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// US2 (054): Move up / Move down on "Meus planos", saved to the account (quickstart § 2).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

async function rowIds(page: import("@playwright/test").Page) {
  return page
    .locator("#plans-list > li")
    .evaluateAll((els) => els.map((el) => el.id));
}

test("Move up and Move down by mouse, the order survives a reload", async ({
  page,
}) => {
  const alpha = await seedPlan(page, [], { name: "Alpha", active: true });
  const zeta = await seedPlan(page, [], { name: "Zeta", active: true });
  await openPlans(page);
  expect(await rowIds(page)).toEqual([`plans-${alpha}`, `plans-${zeta}`]);

  await page.locator(`#plans-move-up-${zeta}`).click();
  await expect
    .poll(() => rowIds(page))
    .toEqual([`plans-${zeta}`, `plans-${alpha}`]);
  await expect(page.locator("#plans-announcer")).toContainText("Zeta");

  await page.reload();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  expect(await rowIds(page)).toEqual([`plans-${zeta}`, `plans-${alpha}`]);

  await page.locator(`#plans-move-down-${zeta}`).click();
  await expect
    .poll(() => rowIds(page))
    .toEqual([`plans-${alpha}`, `plans-${zeta}`]);
});

test("keyboard: focus stays on the pressed control, even when it becomes aria-disabled", async ({
  page,
}) => {
  await seedPlan(page, [], { name: "Alpha", active: true });
  const zeta = await seedPlan(page, [], { name: "Zeta", active: true });
  await openPlans(page);

  const up = page.locator(`#plans-move-up-${zeta}`);
  await up.focus();
  await page.keyboard.press("Enter");
  await expect(up).toHaveAttribute("aria-disabled", "true");
  await expect(up).toBeFocused();
});

test("two tabs: a stale move still leaves a valid order after reload", async ({
  page,
  context,
}) => {
  const alpha = await seedPlan(page, [], { name: "Alpha", active: true });
  const zeta = await seedPlan(page, [], { name: "Zeta", active: true });
  await openPlans(page);
  const other = await context.newPage();
  await openPlans(other);

  await page.locator(`#plans-move-up-${zeta}`).click();
  await expect
    .poll(() => rowIds(page))
    .toEqual([`plans-${zeta}`, `plans-${alpha}`]);
  await other.locator(`#plans-move-up-${zeta}`).click();
  await other.reload();
  await expect(other.locator(".phx-connected").first()).toBeVisible();
  const ids = await rowIds(other);
  expect([...ids].sort()).toEqual([`plans-${alpha}`, `plans-${zeta}`].sort());
});

test("offline: a click leaves the order unchanged", async ({
  page,
  context,
}) => {
  const alpha = await seedPlan(page, [], { name: "Alpha", active: true });
  const zeta = await seedPlan(page, [], { name: "Zeta", active: true });
  await openPlans(page);

  await context.setOffline(true);
  await page.locator(`#plans-move-up-${zeta}`).click();
  expect(await rowIds(page)).toEqual([`plans-${alpha}`, `plans-${zeta}`]);
  await context.setOffline(false);
});

for (const width of [320, 1440]) {
  test(`the move controls fit and are large enough at ${width} px`, async ({
    page,
  }) => {
    await page.setViewportSize({ width, height: 900 });
    await seedPlan(page, [], { name: "Alpha", active: true });
    await seedPlan(page, [], { name: "Zeta", active: true });
    await openPlans(page);

    await expectNoPageHScroll(page);
    await expectTargetsLargeEnough(page);

    const main = await mainContentBox(page);
    for (const row of await page.locator("#plans-list > li").all()) {
      const box = await row.boundingBox();
      if (!box) throw new Error("row not visible");
      expect(box.x).toBeGreaterThanOrEqual(main.left - 1);
      expect(box.x + box.width).toBeLessThanOrEqual(main.left + main.width + 1);
    }
  });
}

// US4 (054): the order stays valid when plans change (quickstart § 4).

async function activeNames(page: import("@playwright/test").Page) {
  const names = await page
    .locator(
      "#plans-list > li:has([id^='plans-active-tag-']) [id^='plans-name-']",
    )
    .allTextContents();
  return names.map((name) => name.trim());
}

test("the order stays valid after deactivate, activate, rename, delete and reactivate", async ({
  page,
}) => {
  const alpha = await seedPlan(page, [], { name: "Alpha", active: true });
  const bravo = await seedPlan(page, [], { name: "Bravo", active: true });
  const charlie = await seedPlan(page, [], { name: "Charlie", active: true });
  await seedPlan(page, [], { name: "Delta", active: false });
  await openPlans(page);

  // The first move saves an order of its own.
  await page.locator(`#plans-move-up-${charlie}`).click();
  await expect
    .poll(() => activeNames(page))
    .toEqual(["Alpha", "Charlie", "Bravo"]);

  await deactivatePlan(page, "Charlie");
  await expect.poll(() => activeNames(page)).toEqual(["Alpha", "Bravo"]);

  await activatePlan(page, "Delta");
  await expect
    .poll(() => activeNames(page))
    .toEqual(["Alpha", "Bravo", "Delta"]);

  await page.locator(`#plans-rename-${alpha}`).click();
  await page
    .locator(`#plans-rename-form-${alpha} input[name='plan[name]']`)
    .fill("Zulu");
  await page
    .locator(`#plans-rename-form-${alpha} button[type='submit']`)
    .click();
  await expect
    .poll(() => activeNames(page))
    .toEqual(["Zulu", "Bravo", "Delta"]);

  await deletePlanTwice(page, page.locator(`#plans-delete-${bravo}`));
  await expect.poll(() => activeNames(page)).toEqual(["Zulu", "Delta"]);

  await activatePlan(page, "Charlie");
  await expect
    .poll(() => activeNames(page))
    .toEqual(["Zulu", "Delta", "Charlie"]);

  await page.reload();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  expect(await activeNames(page)).toEqual(["Zulu", "Delta", "Charlie"]);
});

test("two tabs moving at the same time leave each active plan once", async ({
  page,
  context,
}) => {
  const alpha = await seedPlan(page, [], { name: "Alpha", active: true });
  const bravo = await seedPlan(page, [], { name: "Bravo", active: true });
  const charlie = await seedPlan(page, [], { name: "Charlie", active: true });
  await openPlans(page);
  const other = await context.newPage();
  await openPlans(other);

  await Promise.all([
    page.locator(`#plans-move-up-${charlie}`).click(),
    other.locator(`#plans-move-down-${alpha}`).click(),
  ]);

  await page.reload();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  const ids = await rowIds(page);
  expect([...ids].sort()).toEqual(
    [`plans-${alpha}`, `plans-${bravo}`, `plans-${charlie}`].sort(),
  );
  expect(new Set(ids).size).toBe(3);
});
