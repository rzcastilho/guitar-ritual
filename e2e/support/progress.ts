import { expect, type Page } from "@playwright/test";
import { openPractice, seedPlan, seedTempoEntries, sessionsOn, type SeedTempoEntry } from "./practice";

export { signInFresh } from "./practice";

/** The instant the progress specs pretend it is: Wednesday 2026-12-09 12:00 UTC (09:00 in São Paulo, 21:00 in Tokyo). */
export const WEDNESDAY_NOON_UTC = new Date("2026-12-09T12:00:00Z");

/** Tempo entry logged Sunday 23:30 UTC: Monday 08:30 in Tokyo (this week), Sunday 20:30 in São Paulo (last week). */
export const NEAR_MIDNIGHT: SeedTempoEntry = {
  exercise_name: "Seeded exercise 1",
  bpm: 90,
  logged_at: "2026-12-06T23:30:00Z",
};

/** Opens `/progress` and waits until the LiveView has rendered the loaded page. */
export async function openProgress(page: Page) {
  await page.goto("/progress");
  await expect(page.locator("#progress-heading")).toBeVisible();
  await expect(page.locator("#progress-stats")).toBeVisible();
}

/** Seeds tempo entries for the signed-in user (a plan day gives the entries an exercise to link to). */
export async function seedProgressTempos(page: Page, entries: SeedTempoEntry[]) {
  await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 5 }]);
  await seedTempoEntries(page, entries);
}

/** Inserts one completed practice session per ISO date for the signed-in user (test-only endpoint of the e2e build). */
export async function seedCompletedSessions(page: Page, dates: string[]) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const fields: [string, string][] = [["_csrf_token", csrf]];
  dates.forEach((date, index) => fields.push([`dates[${index}]`, date]));
  const response = await page.request.post("/__test__/practice/sessions/seed", {
    headers: { "content-type": "application/x-www-form-urlencoded" },
    data: new URLSearchParams(fields).toString(),
  });
  expect(response.status()).toBe(204);
}

/** Completes `blocks` five-minute blocks of the Tuesday plan (the clock must already be pinned on that day). */
export async function completeSession(page: Page, blocks: number, date: string) {
  await seedPlan(page, [{ day: 2, count: blocks, duration_minutes: 5 }]);
  await openPractice(page);
  for (let i = 0; i < blocks; i++) await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  await expect.poll(async () => (await sessionsOn(page, date)).length).toBe(1);
}

/** The accessible name of day `weekday` (1 = Monday) of the chart. */
export function dayLabel(page: Page, weekday: number) {
  return page.locator(`#progress-day-${weekday}`).getAttribute("aria-label");
}

/** Tempo entries logged at noon UTC on each of the given ISO dates (e.g. one per earlier week). */
export function entriesOn(dates: string[]): SeedTempoEntry[] {
  return dates.map((date) => ({ exercise_name: "Seeded exercise 1", bpm: 90, logged_at: `${date}T12:00:00Z` }));
}

/** Seeds one tempo entry in each of the three weeks ending with the pinned Wednesday's week. */
export async function seedThreeWeeks(page: Page) {
  await seedProgressTempos(page, entriesOn(["2026-12-09", "2026-12-02", "2026-11-25"]));
}

/** The visible text of the week label (the accessible duplicate is excluded). */
export function weekLabel(page: Page) {
  return page.locator("#progress-week-label > span[aria-hidden='true']");
}
