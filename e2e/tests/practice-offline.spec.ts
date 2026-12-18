import { test, expect } from "@playwright/test";
import {
  TUESDAY,
  TUESDAY_NOON,
  failNextFact,
  openPractice,
  practiceItems,
  seedPlan,
  sessionsOn,
  signInFresh,
} from "../support/practice";
import { installFakeMicrophone, setMicFrequency, silenceMic } from "../support/microphone";
import { recorder, recordFor, recordingRows, skipExplanation } from "../support/recorder";

// US2-3/4 and FR-017: progress made offline is kept, shown as pending, and stored exactly once.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 5 }]);
  await openPractice(page);
});

test("offline completions show as pending and are stored once after reconnecting", async ({ page, context }) => {
  await context.setOffline(true);
  await page.locator("#practice-complete").click();
  // Offline the banner carries the count; the header tag takes over once online.
  await expect(page.locator("#offline-banner")).toBeVisible();
  await expect(page.locator("#offline-pending")).toBeVisible();
  await expect(practiceItems(page).nth(0).locator(".practice-pending-mark")).toBeVisible();
  await expect(page.locator("#practice-blocks > li").nth(0)).toHaveAttribute("data-pending", "true");

  await page.locator("#practice-complete").click();
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");
  expect(await sessionsOn(page, TUESDAY)).toEqual([]);

  await page.clock.runFor(4_000);
  await expect(page.locator("#practice-status")).toContainText("Pendente de envio");

  await context.setOffline(false);
  await expect(page.locator("#practice-sync")).toBeHidden();
  await expect(page.locator("#practice-status")).toContainText("Tudo salvo");
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  expect(await sessionsOn(page, TUESDAY)).toMatchObject([{ minutes: 15, block_count: 3 }]);
});

test("leaving with unsent progress asks for confirmation", async ({ page, context }) => {
  await context.setOffline(true);
  await page.locator("#practice-complete").click();
  await expect(page.locator("#offline-pending")).toBeVisible();

  const dialog = page.waitForEvent("dialog");
  await page.close({ runBeforeUnload: true });
  const prompt = await dialog;
  expect(prompt.type()).toBe("beforeunload");
  await prompt.dismiss();
});

test("a fact refused once by the server is retried and recorded once", async ({ page }) => {
  await failNextFact(page);
  for (let i = 0; i < 3; i++) await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "summary");

  await page.clock.runFor(5_000);
  await expect.poll(async () => (await sessionsOn(page, TUESDAY)).length).toBe(1);
  await page.clock.runFor(30_000);
  expect(await sessionsOn(page, TUESDAY)).toHaveLength(1);
  await expect(page.locator("#practice-sync")).toBeHidden();
});

// FR-007, Principle I: the recorder needs no network once the page is loaded.
test("the recorder records, keeps, plays and deletes while offline", async ({ browser }) => {
  const context = await browser.newContext({ timezoneId: "America/Sao_Paulo" });
  const page = await context.newPage();
  await skipExplanation(page);
  await page.clock.install({ time: TUESDAY_NOON });
  await page.clock.resume();
  await installFakeMicrophone(page);
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["recorder"] }]);
  await openPractice(page);
  await expect(recorder(page)).toHaveAttribute("data-phase", "ready");

  await context.setOffline(true);
  await recordFor(page, 800);
  await page.locator("#recorder-keep").click();
  await expect(recordingRows(page)).toHaveCount(1);

  await page.locator("[data-recording-play]").first().click();
  await expect(page.locator("[data-recording-play] .hero-pause").first()).toBeVisible();
  await page.locator("[data-recording-play]").first().click();

  await page.locator("[data-recording-delete]").first().click();
  await page.locator("[data-recording-delete]").first().click();
  await expect(recordingRows(page)).toHaveCount(0);
  await expect(page.locator("#recorder-empty")).toBeVisible();
  await context.close();
});

// Principle I: Note Reader listens, reads and keeps its trail with no network once the page is loaded.
test("Note Reader starts, reads and keeps its trail while offline", async ({ browser }) => {
  const context = await browser.newContext({ timezoneId: "America/Sao_Paulo" });
  const page = await context.newPage();
  await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
  await page.clock.install({ time: TUESDAY_NOON });
  await page.clock.resume();
  await installFakeMicrophone(page, { frequency: 82.41 });
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["note_reader"] }]);
  await openPractice(page);
  await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "start");

  await context.setOffline(true);
  await page.locator("#note-reader-start").click();
  await expect(page.locator("#note-reader")).toHaveAttribute("data-phase", "listening");
  await expect(page.locator("#note-reader-note")).toHaveText("E2");
  await expect(page.locator("#note-reader-trail li")).toHaveText(["E2"], { timeout: 4000 });

  await setMicFrequency(page, 110);
  await expect(page.locator("#note-reader-note")).toHaveText("A2");
  await expect(page.locator("#note-reader-trail li")).toHaveText(["E2", "A2"], { timeout: 4000 });

  await silenceMic(page);
  await expect(page.locator("#note-reader")).toHaveAttribute("data-has-reading", "false", { timeout: 4000 });
  await expect(page.locator("#note-reader-trail li")).toHaveText(["E2", "A2"]);
  await context.close();
});
