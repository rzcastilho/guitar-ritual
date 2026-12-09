import { test, expect } from "@playwright/test";
import {
  TUESDAY,
  TUESDAY_NOON,
  failNextFact,
  openPractice,
  practiceItems,
  seedPlan,
  sessionsOn,
  signInFresh,
} from "../support/practice";

// US2-3/4 and FR-017: progress made offline is kept, shown as pending, and stored exactly once.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 5 }]);
  await openPractice(page);
});

test("offline completions show as pending and are stored once after reconnecting", async ({ page, context }) => {
  await context.setOffline(true);
  await page.locator("#practice-complete").click();
  // Offline the banner carries the count; the header tag takes over once online.
  await expect(page.locator("#offline-banner")).toBeVisible();
  await expect(page.locator("#offline-pending")).toBeVisible();
  await expect(practiceItems(page).nth(0).locator(".practice-pending-mark")).toBeVisible();
  await expect(page.locator("#practice-blocks > li").nth(0)).toHaveAttribute("data-pending", "true");

  await page.locator("#practice-complete").click();
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  expect(await sessionsOn(page, TUESDAY)).toEqual([]);

  await page.clock.runFor(4_000);
  await expect(page.locator("#practice-status")).toContainText("Pendente de envio");

  await context.setOffline(false);
  await expect(page.locator("#practice-sync")).toBeHidden();
  await expect(page.locator("#practice-status")).toContainText("Tudo salvo");
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  expect(await sessionsOn(page, TUESDAY)).toMatchObject([{ minutes: 15, block_count: 3 }]);
});

test("leaving with unsent progress asks for confirmation", async ({ page, context }) => {
  await context.setOffline(true);
  await page.locator("#practice-complete").click();
  await expect(page.locator("#offline-pending")).toBeVisible();

  const dialog = page.waitForEvent("dialog");
  await page.close({ runBeforeUnload: true });
  const prompt = await dialog;
  expect(prompt.type()).toBe("beforeunload");
  await prompt.dismiss();
});

test("a fact refused once by the server is retried and recorded once", async ({ page }) => {
  await failNextFact(page);
  for (let i = 0; i < 3; i++) await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");

  await page.clock.runFor(5_000);
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  await page.clock.runFor(30_000);
  expect(await sessionsOn(page, TUESDAY)).toHaveLength(1);
  await expect(page.locator("#practice-sync")).toBeHidden();
});
