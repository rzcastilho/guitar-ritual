import { test, expect } from "@playwright/test";
import { TUESDAY, TUESDAY_NOON, openPractice, practiceItems, seedPlan, sessionsOn, signInFresh } from "../support/practice";

// US2-1/2: leaving and coming back the same day restores the session; another day starts clean.

test.use({ timezoneId: "America/Sao_Paulo" });

test("same day: completed block, focus and time left survive a reload", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 5 }]);
  await openPractice(page);

  const items = practiceItems(page);
  await page.locator("#practice-complete").click();
  await expect(items.nth(0)).toContainText("Concluído");

  // Block 2 runs for one minute (4:00 left), then the focus moves to block 3.
  await page.locator("#practice-start").click();
  await page.clock.runFor(60_000);
  await items.nth(2).click();
  await expect(items.nth(2)).toHaveAttribute("aria-pressed", "true");

  await page.reload();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await expect(items.nth(0)).toContainText("Concluído");
  await expect(items.nth(2)).toHaveAttribute("aria-pressed", "true");
  await expect(items.nth(1)).toContainText("04:00 restantes");
  await expect(page.locator("#practice-progress-text")).toHaveText("5 de 15 min");

  // Nothing was recorded: the session is not finished.
  expect(await sessionsOn(page, TUESDAY)).toEqual([]);
});

test("a running timer restored after a reload never shows more than the real time", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }]);
  await openPractice(page);

  await page.locator("#practice-start").click();
  await page.clock.runFor(60_000);
  // The fake clock fires a minute of checkpoints at once; let the device writes land, as the
  // one-per-second writes of a real run would have.
  await page.waitForTimeout(500);
  await page.reload();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");

  // Restored paused, at most the real 4:00 and at least a few seconds below it.
  const [minutes, seconds] = ((await page.locator("#practice-timer").textContent()) ?? "0:00").split(":").map(Number);
  const shown = minutes * 60 + seconds;
  expect(shown).toBeLessThanOrEqual(240);
  expect(shown).toBeGreaterThanOrEqual(235);
  await expect(page.locator("#practice-start")).toBeVisible();
});

test("the next day all blocks are pending again", async ({ page, browser }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [
    { day: 2, count: 2, duration_minutes: 5 },
    { day: 3, count: 2, duration_minutes: 5 },
  ]);
  await openPractice(page);
  await page.locator("#practice-complete").click();
  await expect(practiceItems(page).nth(0)).toContainText("Concluído");

  // The same user, on Wednesday at noon in São Paulo.
  const context = await browser.newContext({
    storageState: await page.context().storageState(),
    timezoneId: "America/Sao_Paulo",
    ignoreHTTPSErrors: true,
    baseURL: test.info().project.use.baseURL,
  });
  const next = await context.newPage();
  await next.clock.install({ time: new Date("2026-12-09T15:00:00Z") });
  await openPractice(next);

  await expect(next.locator("#practice-day")).toContainText("9 de dezembro");
  await expect(next.locator("#practice-progress-text")).toHaveText("0 de 10 min");
  for (const index of [0, 1]) await expect(practiceItems(next).nth(index)).not.toContainText("Concluído");
  await context.close();
});
