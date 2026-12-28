import { test, expect, type Page } from "@playwright/test";
import { TUESDAY, TUESDAY_NOON, openPractice, seedPlan, sessionsOn, signInFresh } from "../support/practice";
import { seedCompletedSessions } from "../support/progress";

// 062 US1: the end-of-session summary shows the week streak, the session just finished already
// counted, online or offline. The practice day is Tuesday 2026-12-08 (week of Monday 2026-12-07).

test.use({ timezoneId: "America/Sao_Paulo" });

// One session in each of the four weeks before this one (Mondays 11-09, 11-16, 11-23, 11-30).
const FOUR_WEEKS = ["2026-11-10", "2026-11-17", "2026-11-24", "2026-12-01"];

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 5 }]);
});

async function finishSession(page: Page) {
  for (let i = 0; i < 3; i++) await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
}

const streak = (page: Page) => page.locator("#practice-summary-streak");

test("four earlier weeks plus this session show five weeks in a row, the longest and today marked", async ({ page }) => {
  await seedCompletedSessions(page, FOUR_WEEKS);
  await openPractice(page);
  await finishSession(page);

  await expect(streak(page)).toHaveAttribute("data-kind", "figures");
  await expect(page.locator("#practice-summary-streak-current")).toHaveText("5 semanas seguidas");
  await expect(page.locator("#practice-summary-streak-longest")).toHaveText("Maior sequência: 5 semanas");
  await expect(page.locator("#practice-summary-streak-days > li")).toHaveCount(7);
  await expect(page.locator("#practice-summary-streak-day-2")).toHaveAttribute("data-today", "true");
  await expect(page.locator("#practice-summary-streak-day-2")).toHaveAttribute("data-practiced", "true");
  await expect(page.locator("#practice-summary-streak-day-1")).toHaveAttribute("data-practiced", "false");
  // The summary heading keeps the focus the engine gave it; the streak never takes it.
  await expect(page.locator("#practice-summary-heading")).toBeFocused();
});

test("the figures stay the same after the server confirms the session (FR-023)", async ({ page }) => {
  await seedCompletedSessions(page, FOUR_WEEKS);
  await openPractice(page);
  await finishSession(page);
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  await expect(page.locator("#practice-sync")).toBeHidden();

  await expect(page.locator("#practice-summary-streak-current")).toHaveText("5 semanas seguidas");
  await expect(page.locator("#practice-summary-streak-day-2")).toHaveAttribute("data-practiced", "true");
  await expect(page.locator("#practice-summary-heading")).toBeFocused();
});

test("a second session in the same week keeps the count and keeps the earlier day marked", async ({ page }) => {
  await seedCompletedSessions(page, [...FOUR_WEEKS, "2026-12-07"]);
  await openPractice(page);
  await finishSession(page);

  await expect(page.locator("#practice-summary-streak-current")).toHaveText("5 semanas seguidas");
  await expect(page.locator("#practice-summary-streak-day-1")).toHaveAttribute("data-practiced", "true");
  await expect(page.locator("#practice-summary-streak-day-2")).toHaveAttribute("data-practiced", "true");
});

test("offline, the summary counts the session with no error", async ({ page, context }) => {
  await seedCompletedSessions(page, FOUR_WEEKS);
  await openPractice(page);

  await context.setOffline(true);
  await finishSession(page);
  await expect(page.locator("#practice-summary-streak-current")).toHaveText("5 semanas seguidas");
  await expect(page.locator("#practice-summary-streak-day-2")).toHaveAttribute("data-practiced", "true");
  await expect(page.locator("#practice-alert")).toHaveText("");
  expect(await sessionsOn(page, TUESDAY).catch(() => [])).toEqual([]);

  await context.setOffline(false);
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  await expect(page.locator("#practice-summary-streak-current")).toHaveText("5 semanas seguidas");
  await expect(page.locator("#practice-summary-heading")).toBeFocused();
});

test("with no snapshot on the device the summary says the session was saved, with no number", async ({ page, context }) => {
  // Strips the snapshot from the server's replies: a profile that never received one.
  await page.routeWebSocket(/\/live\/websocket/, (ws) => {
    const server = ws.connectToServer();
    ws.onMessage((message) => server.send(message));
    server.onMessage((message) => {
      if (typeof message !== "string") return ws.send(message);
      try {
        const frame = JSON.parse(message);
        // A hook reply travels as `{response: {diff: {r: reply}}}`.
        const response = Array.isArray(frame) ? frame[4]?.response : undefined;
        for (const body of [response, response?.diff?.r]) if (body && "streak" in body) delete body.streak;
        ws.send(JSON.stringify(frame));
      } catch {
        ws.send(message);
      }
    });
  });
  await openPractice(page);

  await context.setOffline(true);
  await finishSession(page);
  await expect(streak(page)).toHaveAttribute("data-kind", "saved");
  await expect(page.locator("#practice-summary-streak-saved")).toBeVisible();
  await expect(page.locator("#practice-summary-streak-current")).toHaveCount(0);
  await expect(page.locator("#practice-summary-streak-saved")).not.toHaveText(/\d/);
  await expect(page.locator("#practice-alert")).toHaveText("");
});

// 062 US3: a session opened on Sunday and finished after midnight, offline, belongs to Sunday's
// week (FR-012, FR-013). Sunday 2026-12-13 23:50 in São Paulo; the week is Monday 2026-12-07.
test("offline Sunday to Monday: a session opened on Sunday and finished on Monday counts for Sunday's week", async ({ page, context }) => {
  // The shared setup signed in on Tuesday; move the pinned clock to Sunday night.
  await page.clock.setSystemTime(new Date("2026-12-14T02:50:00Z"));
  await seedPlan(page, [{ day: 7, count: 1, duration_minutes: 5 }], { active: true });
  await seedCompletedSessions(page, FOUR_WEEKS);
  await openPractice(page);

  await context.setOffline(true);
  await page.clock.fastForward(20 * 60_000); // 00:10, already Monday
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");

  await expect(streak(page)).toHaveAttribute("data-kind", "figures");
  await expect(page.locator("#practice-summary-streak-current")).toHaveText("5 semanas seguidas");
  await expect(page.locator("#practice-summary-streak-day-7")).toHaveAttribute("data-today", "true");
  await expect(page.locator("#practice-summary-streak-day-7")).toHaveAttribute("data-practiced", "true");
  await expect(page.locator("#practice-summary-streak-day-1")).toHaveAttribute("data-practiced", "false");
  await expect(page.locator("#practice-alert")).toHaveText("");

  await context.setOffline(false);
  await expect.poll(async () => (await sessionsOn(page, "2026-12-13")).length).toBe(1);
  await expect(page.locator("#practice-summary-streak-current")).toHaveText("5 semanas seguidas");
  await expect(page.locator("#practice-summary-streak-day-7")).toHaveAttribute("data-practiced", "true");
  await expect(page.locator("#practice-summary-streak-day-1")).toHaveAttribute("data-practiced", "false");
});
