import { expect, type Page } from "@playwright/test";
import { seedPlan, signInFresh } from "./plans";

export { seedPlan, signInFresh, type SeedAudio, type SeedClip, type SeedGroup } from "./plans";

/** The instant the practice specs pretend it is: Tuesday 12:00 in São Paulo. */
export const TUESDAY_NOON = new Date("2026-12-08T15:00:00Z");
export const TUESDAY = "2026-12-08";

async function csrf(page: Page) {
  return (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
}

/** Opens Practice and waits until the engine has drawn the day (or the given view). */
export async function openPractice(page: Page, view = "session") {
  await page.goto("/practice");
  await expect(page.locator("#practice-heading")).toBeAttached();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", view);
  await stretchHeartbeat(page);
}

/**
 * A long `page.clock.runFor` outruns the socket heartbeat: its timeout fires on the fake clock
 * while the reply arrives in real time, so the socket would reconnect and reload the day mid-run.
 * The practice specs do not test the heartbeat, so it is stretched to a day.
 */
async function stretchHeartbeat(page: Page) {
  await page.evaluate(() => {
    type HeartbeatSocket = { heartbeatIntervalMs: number; resetHeartbeat(): void };
    const live = (window as unknown as { liveSocket?: { getSocket(): HeartbeatSocket } }).liveSocket;
    const socket = live?.getSocket();
    if (!socket) return;
    socket.heartbeatIntervalMs = 24 * 60 * 60 * 1000;
    socket.resetHeartbeat();
  });
}

/** Makes the next practice fact fail once on the server (answered 503). */
export async function failNextFact(page: Page) {
  const response = await page.request.post("/__test__/practice/fail-next-fact", {
    form: { _csrf_token: await csrf(page) },
  });
  expect(response.status()).toBeLessThan(300);
}

export type RecordedSession = { id: string; date: string; weekday: number; minutes: number; block_count: number };

/** The signed-in user's completed sessions of `date`, straight from the server. */
export async function sessionsOn(page: Page, date: string): Promise<RecordedSession[]> {
  const response = await page.request.get(`/__test__/practice/sessions?date=${date}`);
  expect(response.status()).toBe(200);
  return (await response.json()) as RecordedSession[];
}

/** Pretends the tab is hidden (or visible again) and tells the page. */
export async function setVisibility(page: Page, state: "hidden" | "visible") {
  await page.evaluate((next) => {
    Object.defineProperty(document, "visibilityState", { configurable: true, get: () => next });
    document.dispatchEvent(new Event("visibilitychange"));
  }, state);
}

/** The number the timer shows, in seconds. */
export async function timerSeconds(page: Page): Promise<number> {
  const text = (await page.locator("#practice-timer").textContent()) ?? "0:00";
  const [minutes, seconds] = text.split(":").map(Number);
  return minutes * 60 + seconds;
}

/** Blocks of the list, by position. */
export function practiceItems(page: Page) {
  return page.locator("#practice-blocks > li button");
}

export type RecordedTempoEntry = {
  id: string;
  exercise_id: string | null;
  exercise_name: string;
  bpm: number;
  logged_at: string;
  deleted: boolean;
};

/** The signed-in user's tempo entries, tombstones included, straight from the server. */
export async function tempoEntries(page: Page): Promise<RecordedTempoEntry[]> {
  const response = await page.request.get("/__test__/practice/tempo-entries");
  expect(response.status()).toBe(200);
  return (await response.json()) as RecordedTempoEntry[];
}

export type SeedTempoEntry = {
  /** Linked to the user's exercise of this exact name when there is one (`Seeded exercise <day>`). */
  exercise_name: string;
  bpm: number;
  /** ISO-8601; the seed uses now when missing. */
  logged_at?: string;
};

/** Inserts tempo entries for the signed-in user (test-only endpoint of the e2e build). */
export async function seedTempoEntries(page: Page, entries: SeedTempoEntry[]) {
  const fields: [string, string][] = [["_csrf_token", await csrf(page)]];
  entries.forEach((entry, index) => {
    fields.push([`entries[${index}][exercise_name]`, entry.exercise_name], [`entries[${index}][bpm]`, String(entry.bpm)]);
    if (entry.logged_at !== undefined) fields.push([`entries[${index}][logged_at]`, entry.logged_at]);
  });
  const response = await page.request.post("/__test__/practice/tempo-entries/seed", {
    headers: { "content-type": "application/x-www-form-urlencoded" },
    data: new URLSearchParams(fields).toString(),
  });
  expect(response.status()).toBe(204);
}

/** What the engine records when `#practice-engine` has `data-metronome-probe` (test builds only). */
export type MetronomeProbe = { clicks: number[]; paints: number[]; late: number[] };

/** Click times (scheduled) and indicator paint times in `performance.now()` ms; `late` is each paint minus the time its click is heard. */
export async function metronomeProbe(page: Page): Promise<MetronomeProbe> {
  const probe = await page.evaluate(
    () => (window as unknown as { __metronomeProbe?: MetronomeProbe }).__metronomeProbe ?? null,
  );
  expect(probe, "window.__metronomeProbe is missing: is data-metronome-probe on #practice-engine?").not.toBeNull();
  return probe as MetronomeProbe;
}

/** The well of `tool` in the tools column. */
export function toolWell(page: Page, tool: string) {
  return page.locator(`#practice-tool-${tool}`);
}

/** The prev / start-pause / next row of the timer card. */
export function transport(page: Page) {
  return page.locator("#practice-focus .practice-transport");
}

/** The three layout columns: block list, main and tools. */
export function columns(page: Page) {
  return {
    list: page.locator("#practice-blocks-column"),
    main: page.locator("#practice-main"),
    tools: page.locator("#practice-tools-column"),
  };
}

// The offline-from-the-kept-plan specs (065) run on the real clock in São Paulo.

/** ISO weekday (Monday = 1) of today in São Paulo. */
export function todayWeekday(): number {
  const short = new Intl.DateTimeFormat("en-US", { timeZone: "America/Sao_Paulo", weekday: "short" }).format(new Date());
  return ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].indexOf(short) + 1;
}

/** Signs in, keeps a plan, opens Practice online and waits until the week and the shell are on the device. */
export async function keepPlanOnDevice(page: Page, groups: Parameters<typeof seedPlan>[1]) {
  await signInFresh(page);
  await seedPlan(page, groups);
  await openPractice(page, groups.length === 0 || groups.every((g) => g.day !== todayWeekday()) ? "rest" : "session");
  await waitForKeptWeek(page);
}

/** Waits until the service worker, the kept week and the offline shell are on the device. */
export async function waitForKeptWeek(page: Page) {
  await page.evaluate(() => navigator.serviceWorker.ready);

  await expect
    .poll(
      () =>
        page.evaluate(
          () =>
            new Promise<boolean>((resolve) => {
              const open = indexedDB.open("guitar-ritual");
              open.onerror = () => resolve(false);
              open.onsuccess = () => {
                const db = open.result;
                if (!db.objectStoreNames.contains("kept_weeks")) return resolve(false);
                const count = db.transaction("kept_weeks").objectStore("kept_weeks").count();
                count.onsuccess = () => resolve(count.result > 0);
                count.onerror = () => resolve(false);
              };
            }),
        ),
      { timeout: 15_000 },
    )
    .toBe(true);

  await expect
    .poll(() => page.evaluate(async () => (await caches.keys()).includes("fm-offline-v3") && !!(await caches.match("/offline"))), {
      timeout: 15_000,
    })
    .toBe(true);
}

/** Today's date in São Paulo, as the practice stamps it on its facts. */
export function todaySaoPaulo(): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "America/Sao_Paulo" }).format(new Date());
}
