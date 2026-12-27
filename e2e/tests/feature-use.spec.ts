import { test, expect, type Page } from "@playwright/test";
import { installFakeMicrophone } from "../support/microphone";
import { deviceRecords, failNextFeatureUse, featureUseRows, putDeviceRecord } from "../support/feature_use";
import { openPractice, seedPlan, signInFresh } from "../support/practice";
import { recorder, recordFor, skipExplanation } from "../support/recorder";

// 058: using an advanced feature stores one anonymous fact per account, feature and day, without
// ever slowing practice or showing a message, offline or when the server fails (quickstart check 10).
// The real clock is used: the server accepts only dates close to its own day.

test.use({ timezoneId: "UTC" });

const weekday = () => ((new Date().getUTCDay() + 6) % 7) + 1;
const today = (page: Page) => page.evaluate(() => new Date().toISOString().slice(0, 10));

async function setUp(page: Page, tools: string[]) {
  await skipExplanation(page);
  await installFakeMicrophone(page, { frequency: 82.41 });
  await signInFresh(page);
  await seedPlan(page, [{ day: weekday(), count: 1, duration_minutes: 5, tools, start_bpm: 200, target_bpm: 240 }]);
  await openPractice(page);
}

test("running the speed trainer five times stores one row for the day", async ({ page }) => {
  await setUp(page, ["metronome"]);
  await page.locator("#metronome-mode-trainer").check();
  await expect(page.locator("#metronome-trainer")).toBeVisible();

  for (let run = 0; run < 5; run++) {
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "off");
  }

  await expect.poll(() => featureUseRows(page)).toEqual([{ feature: "speed_trainer", date: await today(page), mine: true }]);
  // The server is asked once: the device already knows today's fact.
  expect(await deviceRecords(page)).toMatchObject([{ feature: "speed_trainer", state: "sent" }]);
});

test("Note Reader offline shows no message and the row, with the day of use, arrives after reconnecting", async ({ page, context }) => {
  await setUp(page, ["note_reader"]);
  const dayOfUse = await today(page);

  await context.setOffline(true);
  await page.locator("#note-reader-start").click();
  await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
  await expect(page.locator("#note-reader-note")).toHaveText("E2");
  await expect(page.locator("#offline-pending")).toBeHidden();

  // The device keeps the fact until the connection returns, even if the day changes meanwhile.
  await expect.poll(async () => (await deviceRecords(page)).map((r) => r.state)).toEqual(["pending"]);
  await page.clock.install({ time: new Date(Date.now() + 24 * 60 * 60 * 1000) });
  await page.clock.resume();

  await context.setOffline(false);
  await expect.poll(() => featureUseRows(page), { timeout: 20_000 }).toEqual([{ feature: "note_reader", date: dayOfUse, mine: true }]);
  await expect.poll(async () => (await deviceRecords(page)).map((r) => r.state)).toEqual(["sent"]);
});

test("a failing server leaves the recorder untouched and the fact is stored by the retry", async ({ page }) => {
  await setUp(page, ["recorder"]);
  await failNextFeatureUse(page);

  await recordFor(page, 1000);
  await expect(recorder(page)).toBeAttached();
  await expect(page.locator("#recorder-review")).toBeVisible();
  await expect(page.locator("#offline-pending")).toBeHidden();
  await expect(page.locator("[role='alert']:visible")).toHaveCount(0);

  await expect.poll(() => featureUseRows(page), { timeout: 20_000 }).toEqual([{ feature: "recorder", date: await today(page), mine: true }]);
});

test("signed out, nothing is recorded and a leftover record of an account is deleted", async ({ page }) => {
  await page.goto("/sign-in");
  await putDeviceRecord(page, {
    key: "someone|recorder|2026-12-27",
    owner: "someone",
    feature: "recorder",
    date: "2026-12-27",
    state: "pending",
    createdAt: Date.now(),
  });
  expect(await deviceRecords(page)).toHaveLength(1);

  const posts: string[] = [];
  page.on("request", (request) => {
    if (request.url().includes("/metrics/feature-use")) posts.push(request.url());
  });
  await page.reload();
  await expect.poll(() => deviceRecords(page)).toEqual([]);
  expect(posts).toEqual([]);
});
