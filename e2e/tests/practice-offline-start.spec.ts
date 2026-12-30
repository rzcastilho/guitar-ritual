import { test, expect } from "@playwright/test";
import { keepPlanOnDevice, metronomeProbe, practiceItems, signInFresh, todayWeekday } from "../support/practice";

// 065 US1: today's practice opens with no connection from the plan kept on the device, also when
// the network does not answer within five seconds. The worker serves the cached app shell, which
// starts the engine on the kept week (contracts/service-worker-offline.md).

test.use({ timezoneId: "America/Sao_Paulo" });

// The five-second case holds the worker's own request to /practice; Chromium reports (and so
// Playwright can route) a service worker's network only with this switch.
process.env.PW_EXPERIMENTAL_SERVICE_WORKER_NETWORK_EVENTS = "1";

test("opens today's blocks offline, in order, within three seconds", async ({ page, context }) => {
  await keepPlanOnDevice(page, [{ day: todayWeekday(), count: 3, duration_minutes: 5, tools: ["metronome"] }]);
  await context.setOffline(true);

  const started = Date.now();
  await page.goto("/practice");
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");
  expect(Date.now() - started).toBeLessThan(3_000);

  await expect(page.locator("#practice-heading")).toBeVisible();
  await expect(page.locator("#offline-notice")).toBeHidden();
  await expect(practiceItems(page)).toHaveCount(3);
});

test("the offline practice says when the plan was confirmed; the live one does not", async ({ page, context }) => {
  await keepPlanOnDevice(page, [{ day: todayWeekday(), count: 1, duration_minutes: 5 }]);
  // Online, the live plan is on the screen: no line.
  await expect(page.locator("#practice-plan-from")).toHaveCount(0);

  await context.setOffline(true);
  await page.goto("/practice");
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");

  const line = page.locator("#practice-plan-from");
  await expect(line).toBeVisible();
  await expect(line).not.toHaveAttribute("role", "status");
  await expect(line).toHaveText(/\S/);
});

test("the timer and the metronome work with no network request", async ({ page, context }) => {
  await keepPlanOnDevice(page, [{ day: todayWeekday(), count: 1, duration_minutes: 5, tools: ["metronome"] }]);
  await context.setOffline(true);
  await page.goto("/practice");
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");

  const requests: string[] = [];
  page.on("request", (request) => requests.push(request.url()));

  await page.locator("#practice-start").click();
  await expect(page.locator("#practice-pause")).toBeVisible();
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-metronome-sound", "running");
  await page.waitForTimeout(1_500);

  expect(requests).toEqual([]);
});

test("a video is replaced by the connection notice and the page keeps working", async ({ page, context }) => {
  await keepPlanOnDevice(page, [
    { day: todayWeekday(), count: 1, duration_minutes: 5, clips: [{ video_id: "dQw4w9WgXcQ", start: 0, end: 30, name: "Intro" }] },
  ]);
  await context.setOffline(true);
  await page.goto("/practice");
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");

  await expect(page.locator("[id^='practice-media-offline-']")).toBeVisible();
  await expect(page.locator("#practice-player")).toBeHidden();
  await page.locator("#practice-start").click();
  await expect(page.locator("#practice-pause")).toBeVisible();
});

test("a day with nothing planned shows the empty day, not a failure", async ({ page, context }) => {
  const other = (todayWeekday() % 7) + 1;
  await keepPlanOnDevice(page, [{ day: other, count: 1, duration_minutes: 5 }]);
  await context.setOffline(true);
  await page.goto("/practice");

  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "rest");
  await expect(page.locator("#practice-alert")).toHaveText("");
});

test("with no kept plan the offline notice is shown, as before", async ({ page, context }) => {
  await signInFresh(page);
  await page.goto("/terms");
  await page.evaluate(() => navigator.serviceWorker.ready);
  await expect
    .poll(() => page.evaluate(async () => !!(await caches.match("/offline"))), { timeout: 15_000 })
    .toBe(true);
  await page.evaluate(async () => {
    const open = indexedDB.open("guitar-ritual");
    await new Promise((resolve) => (open.onsuccess = () => resolve(null)));
    if (open.result.objectStoreNames.contains("kept_weeks")) {
      open.result.transaction("kept_weeks", "readwrite").objectStore("kept_weeks").clear();
    }
  });
  await context.setOffline(true);
  await page.goto("/practice");

  await expect(page.locator("#offline-notice")).toBeVisible();
  await expect(page.locator("#try-again")).toBeVisible();
  await expect(page.locator("#practice-offline-root")).toBeHidden();
});

test("a /practice that does not answer within five seconds opens from the kept plan", async ({ page, context }) => {
  await keepPlanOnDevice(page, [{ day: todayWeekday(), count: 2, duration_minutes: 5 }]);
  // Hold the worker's own request to /practice for longer than it waits, then let it through; the
  // browser's navigation to the worker is not held.
  await context.route("**/practice", async (route) => {
    if (!route.request().serviceWorker()) return route.continue();
    await new Promise((resolve) => setTimeout(resolve, 8_000));
    await route.continue().catch(() => {});
  });

  const started = Date.now();
  await page.goto("/practice");
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session", { timeout: 12_000 });
  expect(Date.now() - started).toBeGreaterThanOrEqual(4_500);
  await expect(practiceItems(page)).toHaveCount(2);
});

// Principle III: the engine on the kept week is the same engine; its clicks keep the same grid.
test("@timing offline metronome at 120 bpm keeps every click interval within 5 ms", async ({ page, context }) => {
  test.setTimeout(120_000);
  await keepPlanOnDevice(page, [
    { day: todayWeekday(), count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 120, target_bpm: 140 },
  ]);
  await context.setOffline(true);
  await page.goto("/practice");
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");

  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-metronome-sound", "running");
  await page.waitForTimeout(20_000);

  const { clicks } = await metronomeProbe(page);
  expect(clicks.length).toBeGreaterThan(30);
  const sorted = [...clicks].sort((a, b) => a - b);
  let worst = 0;
  for (let i = 1; i < sorted.length; i++) worst = Math.max(worst, Math.abs(sorted[i] - sorted[i - 1] - 500));
  expect(worst, `max |interval − 500 ms| = ${worst.toFixed(2)} ms`).toBeLessThanOrEqual(5);
});

test("the installed app starts at /practice, which is the address the worker serves offline", async ({ page }) => {
  const response = await page.request.get("/manifest.webmanifest");
  expect(response.ok()).toBe(true);
  expect((await response.json()).start_url).toBe("/practice");
});
