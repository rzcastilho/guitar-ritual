import { test, expect, type Page } from "@playwright/test";
import {
  keepPlanOnDevice,
  practiceItems,
  sessionsOn,
  tempoEntries,
  todaySaoPaulo,
  todayWeekday,
} from "../support/practice";

// 065 US2: what is done with no connection stays on the device, shows as pending, survives a
// reload and is sent once, in order, when the connection is back — also from a second window, after
// a lost reply, and at the next opening when no window was open at reconnection.

test.use({ timezoneId: "America/Sao_Paulo" });

const PLAN = () => [{ day: todayWeekday(), count: 1, duration_minutes: 5, tools: ["metronome"] }];

/** Opens the offline shell on `/practice`. */
async function openOffline(page: Page, view = "session") {
  await page.goto("/practice");
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", view);
}

/** Logs a tempo, completes the only block and lands on the summary, all with no connection. */
async function practiceOffline(page: Page) {
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-metronome-sound", "running");
  await page.waitForTimeout(1_200);
  await page.locator("#tempo-log-add").click();
  await expect(page.locator("#tempo-log-list [data-pending='true']")).toHaveCount(1);
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "summary");
}

test("offline facts show as pending, survive a reload and are sent once on reconnect", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await context.setOffline(true);
  await openOffline(page);
  await practiceOffline(page);

  // The waiting tag counts the facts on the device.
  await expect(page.locator("#practice-sync")).toBeVisible();

  // The page asks before it closes with facts waiting (R-14); the reload goes ahead.
  page.on("dialog", (dialog) => void dialog.accept());

  // A reload offline keeps the finished day and what waits to be sent.
  await page.reload();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "summary");
  await expect(page.locator("#practice-sync")).toBeVisible();

  await context.setOffline(false);
  await expect.poll(async () => (await sessionsOn(page, todaySaoPaulo())).length, { timeout: 30_000 }).toBe(1);
  await expect.poll(async () => (await tempoEntries(page)).length).toBe(1);
  await expect(page.locator("#practice-sync")).toBeHidden();

  // Nothing is sent a second time.
  await page.waitForTimeout(1_500);
  expect(await sessionsOn(page, todaySaoPaulo())).toHaveLength(1);
  expect((await tempoEntries(page)).filter((entry) => !entry.deleted)).toHaveLength(1);
});

test("two windows and a lost reply still leave one session and one tempo in Progress", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await context.setOffline(true);
  await openOffline(page);
  await practiceOffline(page);

  const second = await context.newPage();
  await openOffline(second, "summary");

  // The server applies the first fact but its answer never arrives: the device sends it again.
  let dropped = false;
  await context.route("**/practice/facts", async (route) => {
    if (dropped) return route.continue();
    dropped = true;
    await route.fetch();
    await route.abort("failed");
  });

  await context.setOffline(false);
  await expect.poll(async () => (await sessionsOn(page, todaySaoPaulo())).length, { timeout: 45_000 }).toBe(1);
  await expect.poll(async () => (await tempoEntries(page)).filter((entry) => !entry.deleted).length).toBe(1);
  await expect(page.locator("#practice-sync")).toBeHidden({ timeout: 45_000 });

  await page.waitForTimeout(1_500);
  expect(await sessionsOn(page, todaySaoPaulo())).toHaveLength(1);
  expect((await tempoEntries(page)).filter((entry) => !entry.deleted)).toHaveLength(1);
});

test("facts made offline are sent at the next opening when no window was open at reconnection", async ({ page, context }) => {
  await keepPlanOnDevice(page, PLAN());
  await context.setOffline(true);
  await openOffline(page);
  await practiceOffline(page);

  // The window goes away while offline; the connection returns with nothing open.
  await page.close({ runBeforeUnload: false });
  await context.setOffline(false);

  const next = await context.newPage();
  await next.goto("/practice");
  await expect(next.locator("#practice-engine")).toBeAttached();
  await expect.poll(async () => (await sessionsOn(next, todaySaoPaulo())).length, { timeout: 30_000 }).toBe(1);
  await expect.poll(async () => (await tempoEntries(next)).filter((entry) => !entry.deleted).length).toBe(1);
  await expect(practiceItems(next)).toHaveCount(1);
});
