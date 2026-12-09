import { test, expect } from "@playwright/test";
import {
  TUESDAY_NOON,
  openPractice,
  seedPlan,
  setVisibility,
  signInFresh,
  practiceItems,
  timerSeconds,
  transport,
} from "../support/practice";

// US1: the timer follows the clock, not the screen; zero shows a choice and a sound status.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 2, duration_minutes: 10 }]);
  await openPractice(page);
});

test("3 minutes with the tab hidden are not lost", async ({ page }) => {
  await page.locator("#practice-start").click();
  await page.clock.runFor(60_000);
  await setVisibility(page, "hidden");
  await page.clock.fastForward(180_000);
  await setVisibility(page, "visible");

  const shown = await timerSeconds(page);
  expect(Math.abs(shown - (600 - 240))).toBeLessThanOrEqual(1);
});

test("a 10-minute run drifts at most 1 s", async ({ page }) => {
  await page.locator("#practice-start").click();
  await page.clock.runFor(5 * 60_000);
  expect(Math.abs((await timerSeconds(page)) - 300)).toBeLessThanOrEqual(1);
  await page.clock.runFor(5 * 60_000 - 2_000);
  expect(await timerSeconds(page)).toBeLessThanOrEqual(2);
});

test("the timer reads MM:SS", async ({ page }) => {
  await expect(page.locator("#practice-timer")).toHaveText("10:00");
  await page.locator("#practice-start").click();
  await page.clock.runFor(61_000);
  await expect(page.locator("#practice-timer")).toHaveText("08:59");
  await page.locator("#practice-pause").click();
  await expect(page.locator("#practice-start")).toBeVisible();
});

test("at zero the notice appears below the transport, once, without the alert", async ({ page }) => {
  await page.locator("#practice-start").click();
  await page.clock.runFor(10 * 60_000 + 500);

  await expect(page.locator("#practice-timer")).toHaveText("00:00");
  const notice = page.locator("#practice-focus #practice-zero");
  await expect(notice).toBeVisible();
  await expect(notice.locator(".notice-title")).toHaveText("Tempo esgotado.");
  await expect(notice).toHaveText(/^Tempo esgotado\./);
  await expect(page.locator("#practice-alert")).toHaveText("");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-sound", /scheduled|played|blocked/);
  await expect(page.locator("#practice-start")).toHaveAttribute("aria-disabled", "true");

  const transportBox = await transport(page).boundingBox();
  const noticeBox = await notice.boundingBox();
  expect(noticeBox!.y).toBeGreaterThanOrEqual(transportBox!.y + transportBox!.height - 1);

  // The body is written once: a later tick leaves the same text and nodes in place.
  const handle = await notice.locator(".notice-title").elementHandle();
  await page.clock.runFor(2_000);
  expect(await handle!.evaluate((node) => node.isConnected)).toBe(true);
  await expect(page.locator("#practice-alert")).toHaveText("");

  // The block is not completed automatically.
  await expect(page.locator("#practice-complete")).toBeVisible();

  await page.locator("#practice-zero-restart").click();
  await expect(page.locator("#practice-timer")).toHaveText("10:00");
  await expect(page.locator("#practice-zero")).toHaveCount(0);
});

test("restart clears a completed block", async ({ page }) => {
  await page.locator("#practice-complete").click();
  await page.locator("#practice-block-" + (await firstBlockId(page))).click();
  await expect(page.locator(".practice-completed")).toBeVisible();
  await page.locator("#practice-restart").click();
  await expect(page.locator(".practice-completed")).toHaveCount(0);
  await expect(page.locator("#practice-start")).toBeVisible();
});

async function firstBlockId(page: import("@playwright/test").Page) {
  const id = await practiceItems(page).first().getAttribute("id");
  return id!.replace("practice-block-", "");
}
