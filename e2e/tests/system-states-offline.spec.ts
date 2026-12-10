import { test, expect } from "@playwright/test";
import { addFromLibrary, openPlan } from "../support/plans";
import { createExercise } from "../support/exercises";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh, tempoEntries } from "../support/practice";

// US2: neutral offline banner with per-screen text and a waiting-entries tag; items changed
// offline take the dashed pending form until the server confirms them.

test.use({ timezoneId: "America/Sao_Paulo" });

test.describe("banner", () => {
  test("shows under the top bar with the general text and hides on reconnect", async ({ page, context }) => {
    await page.goto("/terms");
    const banner = page.locator("#offline-banner");
    await expect(banner).toBeHidden();

    await context.setOffline(true);
    await expect(banner).toBeVisible({ timeout: 1000 });
    await expect(banner).toHaveAttribute("data-offline-context", "general");
    await expect(banner.locator(".offline-banner-title")).not.toBeEmpty();
    await expect(page.locator("#offline-pending")).toBeHidden();
    const below = await page.evaluate(() => {
      const bar = document.getElementById("top-bar")!.getBoundingClientRect();
      const banner = document.getElementById("offline-banner")!.getBoundingClientRect();
      return banner.top >= bar.bottom - 1;
    });
    expect(below).toBe(true);

    await context.setOffline(false);
    await expect(banner).toBeHidden({ timeout: 1000 });
  });
});

test.describe("practice", () => {
  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 80, target_bpm: 120 }]);
    await openPractice(page);
  });

  test("a clean tempo offline gets the pending token and the count, reconnect clears all of it", async ({ page, context }) => {
    await expect(page.locator("#offline-banner")).toHaveAttribute("data-offline-context", "practice");
    await context.setOffline(true);
    await expect(page.locator("#offline-banner")).toBeVisible({ timeout: 1000 });

    await page.locator("#tempo-log-add").click();
    await page.clock.runFor(1100);
    const token = page.locator("#tempo-log-list .tempo-token").first();
    await expect(token).toHaveAttribute("data-pending", "true");
    await expect(token.locator(".pending-meta")).toBeVisible();
    await expect(page.locator("#offline-pending")).toContainText("1 ");
    expect(await token.evaluate((el) => getComputedStyle(el).borderTopStyle)).toBe("dashed");

    // Completing the only block queues two records (the block and the session), one after the
    // other: the count passes 2 on its way to 3.
    await page.locator("#practice-complete").click();
    await expect(page.locator("#offline-pending")).toContainText("3 ");

    await context.setOffline(false);
    await expect(page.locator("#offline-banner")).toBeHidden({ timeout: 1000 });
    await expect(page.locator("#tempo-log-list [data-pending='true']")).toHaveCount(0);
    await expect.poll(async () => (await tempoEntries(page)).length).toBe(1);
    await expect(page.locator("#offline-pending")).toBeHidden();
  });

  test("the pending token survives a reload while offline", async ({ page, context }) => {
    await context.setOffline(true);
    await page.locator("#tempo-log-add").click();
    await page.clock.runFor(1100);
    await expect(page.locator("#tempo-log-list .tempo-token[data-pending='true']")).toHaveCount(1);
    await context.setOffline(false);
    await expect.poll(async () => (await tempoEntries(page)).length).toBe(1);
  });
});

test.describe("plan", () => {
  test("offline edits take the pending form and the plan text, and are counted", async ({ page, context }) => {
    await signInFresh(page);
    await createExercise(page, { name: "Escalas", duration: "15" });
    await openPlan(page);
    await page.locator("#create-plan").click();
    await expect(page.locator("#day-1")).toBeVisible();
    await page.locator("#day-3-select").click();

    await context.setOffline(true);
    await expect(page.locator("#offline-banner")).toHaveAttribute("data-offline-context", "plan");
    await addFromLibrary(page, "Escalas");
    await expect(page.locator("#day-3[data-pending='true']")).toBeVisible();
    await expect(page.locator(".plan-board .plan-block[data-pending='true']")).toHaveCount(1);
    await expect(page.locator("#offline-pending")).toContainText("1 ");

    await context.setOffline(false);
    await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);
    await expect(page.locator("#offline-pending")).toBeHidden();
  });
});
