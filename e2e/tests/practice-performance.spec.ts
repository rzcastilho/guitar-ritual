import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, seedPlan, signInFresh } from "../support/practice";

// SC-001: a 30-block day is usable in under 2 s.

test.use({ timezoneId: "America/Sao_Paulo" });

test("30 blocks: Start is usable in under 2 s", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 30, duration_minutes: 5 }]);

  const started = Date.now();
  await page.goto("/practice");
  await expect(page.locator("#practice-start")).toBeVisible({ timeout: 2_000 });
  expect(Date.now() - started).toBeLessThan(2_000);
  await expect(page.locator("#practice-blocks > li")).toHaveCount(30);
});
