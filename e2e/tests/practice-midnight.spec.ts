import { test, expect } from "@playwright/test";
import { TUESDAY, openPractice, seedPlan, sessionsOn, signInFresh } from "../support/practice";

// FR-012: the session belongs to the date it opened on, even if it ends after midnight.

test.use({ timezoneId: "America/Sao_Paulo" });

test("a block completed after midnight, sent after reconnecting, is recorded on the opening date", async ({ page, context }) => {
  // 23:50 on Tuesday in São Paulo.
  await page.clock.install({ time: new Date("2026-12-09T02:50:00Z") });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }]);
  await openPractice(page);
  await expect(page.locator("#practice-day")).toContainText("8 de dezembro");

  await context.setOffline(true);
  await page.clock.fastForward(20 * 60_000); // 00:10, already Wednesday
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect(page.locator("#practice-day")).toContainText("8 de dezembro");

  await context.setOffline(false);
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  const [session] = await sessionsOn(page, TUESDAY);
  expect(session).toMatchObject({ date: TUESDAY, weekday: 2, minutes: 5, block_count: 1 });
  expect(await sessionsOn(page, "2026-12-09")).toEqual([]);
});
