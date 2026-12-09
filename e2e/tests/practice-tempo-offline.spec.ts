import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh, tempoEntries } from "../support/practice";

// US5: offline everything keeps working, deleting a pending entry never reaches the server,
// and blocked audio degrades to the visual clock with a polite message.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 80, target_bpm: 120 }]);
});

async function log(page: import("@playwright/test").Page, press: string[] = []) {
  for (const key of press) await page.locator(key).click();
  await page.locator("#tempo-log-add").click();
  await page.clock.runFor(1100);
}

test("offline: logs stay pending, a pending delete never reaches the server, reconnect clears the markers", async ({ page, context }) => {
  await openPractice(page);
  await context.setOffline(true);

  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#metronome-toggle")).toHaveAttribute("aria-pressed", "true");
  await log(page);
  await log(page, ["#metronome-step-p5"]);
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(2);
  await expect(page.locator("#tempo-log-list [data-pending='true']")).toHaveCount(2);

  // Deleting a pending entry removes it locally; the server never hears of it.
  await page.locator("#tempo-log-list > li").nth(1).locator("button").click();
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);
  expect(await tempoEntries(page)).toEqual([]);

  await context.setOffline(false);
  await expect(page.locator("#tempo-log-list [data-pending='true']")).toHaveCount(0);
  await expect.poll(async () => (await tempoEntries(page)).map((e) => e.bpm)).toEqual([80]);
  const all = await tempoEntries(page);
  expect(all.some((e) => e.deleted)).toBe(false);
});

test("a delete of a synced entry made offline reaches the server after reconnecting", async ({ page, context }) => {
  await openPractice(page);
  await log(page);
  await expect.poll(async () => (await tempoEntries(page)).length).toBe(1);

  await context.setOffline(true);
  await page.locator("#tempo-log-list > li").nth(0).locator("button").click();
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(0);
  await context.setOffline(false);
  await expect.poll(async () => (await tempoEntries(page)).filter((e) => !e.deleted)).toEqual([]);
});

test("audio blocked: the message shows while the indicator keeps running", async ({ page }) => {
  await page.addInitScript(() => {
    class LockedContext {
      state = "suspended";
      currentTime = 0;
      destination = {};
      resume() {
        return new Promise<void>(() => undefined);
      }
      addEventListener() {}
      removeEventListener() {}
      createGain() {
        return { gain: { setValueAtTime() {}, linearRampToValueAtTime() {} }, connect() {}, disconnect() {} };
      }
      createOscillator() {
        return { frequency: { value: 0 }, connect() {}, disconnect() {}, start() {}, stop() {} };
      }
    }
    (window as unknown as { AudioContext: unknown }).AudioContext = LockedContext;
  });
  await openPractice(page);
  await page.locator("#metronome-toggle").click();
  await page.clock.runFor(1200);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-sound", "blocked");
  await expect(page.locator("#metronome-sound-message")).not.toBeEmpty();

  const current = () => page.locator("#metronome-indicator .metronome-mark[data-current]").count();
  const seen = new Set<string>();
  for (let i = 0; i < 6; i++) {
    await page.clock.runFor(800);
    seen.add(String(await page.locator("#metronome-beat-text").textContent()));
  }
  expect(await current()).toBe(1);
  expect(seen.size).toBeGreaterThan(1);

  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#metronome-sound-message")).toBeEmpty();
});
