import { test, expect } from "@playwright/test";
import { TUESDAY, TUESDAY_NOON, openPractice, practiceItems, seedPlan, sessionsOn, signInFresh } from "../support/practice";

// R-14: two tabs of the same user never record the same completion twice, and the latest
// saved state wins when the day is opened again.

test.use({ timezoneId: "America/Sao_Paulo" });

test("both tabs finish the same blocks: one record; a new tab shows the latest state", async ({ page, context }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 5 }]);
  await openPractice(page);

  const other = await context.newPage();
  await openPractice(other);

  await page.locator("#practice-complete").click();
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await other.locator("#practice-complete").click();
  await other.locator("#practice-complete").click();
  await expect(other.locator("#practice-engine")).toHaveAttribute("data-view", "summary");

  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBeGreaterThanOrEqual(1);
  await page.clock.runFor(10_000);
  expect(await sessionsOn(page, TUESDAY)).toHaveLength(1);

  const third = await context.newPage();
  await openPractice(third, "summary");
  await expect(practiceItems(third).nth(0)).toContainText("Concluído");
  await expect(practiceItems(third).nth(1)).toContainText("Concluído");
});
