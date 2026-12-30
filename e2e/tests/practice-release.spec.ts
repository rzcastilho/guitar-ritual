import { test, expect, type Page } from "@playwright/test";
import { openPractice, seedPlan, signInFresh, timerSeconds } from "../support/practice";

// 064 US4 (SC-007, FR-013, FR-014): a release during a session never reloads or interrupts it;
// the new service worker takes over at the next full load.

test.use({ timezoneId: "UTC" });

type Live = { disconnect(): void; connect(): void };

/** Waits for an active worker, then reloads so the page is controlled by it (no `clients.claim`). */
async function controlledByWorker(page: Page) {
  await page.evaluate(() => navigator.serviceWorker.ready);
  await page.reload();
  await page.waitForFunction(() => navigator.serviceWorker.controller !== null);
}

test("a socket drop and a new service worker leave the running session untouched", async ({ page, context }) => {
  // A different body for every /sw.js fetch after the first makes the browser see a new version.
  let version = 0;
  await context.route("**/sw.js", async (route) => {
    const response = await route.fetch();
    const body = await response.text();
    await route.fulfill({ response, body: `${body}\n// release ${version}\n` });
  });

  await signInFresh(page);
  const weekday = ((new Date().getUTCDay() + 6) % 7) + 1;
  await seedPlan(page, [{ day: weekday, count: 2, duration_minutes: 5 }]);
  await openPractice(page);
  await controlledByWorker(page);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");

  const navigations: string[] = [];
  page.on("framenavigated", (frame) => {
    if (frame === page.mainFrame()) navigations.push(frame.url());
  });
  await page.evaluate(() => {
    (window as unknown as { __alive: boolean }).__alive = true;
  });

  await page.locator("#practice-start").click();
  await expect(page.locator("#practice-pause")).toBeVisible();
  const before = await timerSeconds(page);

  // The release: the socket drops and comes back while a new worker installs and activates.
  await page.evaluate(() => (window as unknown as { liveSocket: Live }).liveSocket.disconnect());
  version += 1;
  await page.evaluate(async () => {
    const registration = await navigator.serviceWorker.getRegistration();
    await registration?.update();
  });
  await page.evaluate(() => (window as unknown as { liveSocket: Live }).liveSocket.connect());

  await expect.poll(() => timerSeconds(page), { timeout: 10_000 }).toBeLessThan(before);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await expect(page.locator("#practice-pause")).toBeVisible();
  await expect(page.locator("#practice-alert")).toHaveText("");
  await expect(page.locator("[role='dialog'], [role='alertdialog']")).toHaveCount(0);

  expect(navigations).toEqual([]);
  expect(await page.evaluate(() => (window as unknown as { __alive?: boolean }).__alive)).toBe(true);

  // The next full load runs with the new version: only its cache is left and it controls the page.
  await page.reload();
  await page.waitForFunction(() => navigator.serviceWorker.controller !== null);
  const caches = await page.evaluate(() => globalThis.caches.keys());
  expect(caches).toEqual(["fm-offline-v3"]);
});
