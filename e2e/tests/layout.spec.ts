import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { SCREENS, isGated, isServed } from "../support/screens";
import { expectLayoutSound } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";
import { openPlan, openPlanBoard, seedPlan, signInFresh } from "../support/plans";
import { expandText } from "../support/expansion";

for (const path of SCREENS) {
  for (const width of [320, 768, 1920]) {
    test(`${path} at ${width}px: sound layout, 44px targets, and +40% text`, async ({ page, request }) => {
      test.skip(!(await isServed(request, path)), "screen not served yet");
      await page.setViewportSize({ width, height: 900 });
      if (isGated(path)) await signIn(page);
      await page.goto(path);
      await expectLayoutSound(page);
      await expectTargetsLargeEnough(page);

      await expandText(page);
      await expectLayoutSound(page);
      await expectTargetsLargeEnough(page);
    });
  }
}

// The populated week, from the narrow single column to the wide side-by-side layout (FR-015).
for (const width of [320, 768, 1024, 1280, 1920]) {
  test(`/plan populated at ${width}px: no horizontal scroll, 44px targets`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openPlan(page);
    await seedPlan(page, [
      { day: 1, count: 3, duration_minutes: 15 },
      { day: 3, count: 2, duration_minutes: 30 },
    ]);
    await openPlanBoard(page);
    await expect(page.locator("#day-1 .plan-block")).toHaveCount(3);
    await expectLayoutSound(page);
    await expectTargetsLargeEnough(page);

    await page.locator("#day-1 .plan-block button").first().click();
    await expect(page.locator("#block-duration")).toBeVisible();
    await expectLayoutSound(page);
    await expectTargetsLargeEnough(page);
  });
}
