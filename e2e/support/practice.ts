import { expect, type Page } from "@playwright/test";

export { seedPlan, signInFresh, type SeedClip, type SeedGroup } from "./plans";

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
