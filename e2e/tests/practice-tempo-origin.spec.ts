import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, practiceItems, seedPlan, seedTempoEntries, signInFresh } from "../support/practice";

// US2: every block focus starts at the exercise's last clean tempo, else the block's starting tempo.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [
    { day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 70, target_bpm: 100 },
    { day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 60, target_bpm: 80 },
    { day: 2, count: 1, duration_minutes: 5 },
  ]);
});

test("opens at the last clean tempo with its date and the target", async ({ page }) => {
  await seedTempoEntries(page, [
    { exercise_name: "Seeded exercise 2", bpm: 85, logged_at: "2026-12-01T12:00:00Z" },
    { exercise_name: "Seeded exercise 2", bpm: 92, logged_at: "2026-12-05T12:00:00Z" },
  ]);
  await openPractice(page);
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "92");
  await expect(page.locator("#metronome-origin")).not.toBeEmpty();
  await expect(page.locator("#metronome-target")).toContainText("100");
});

test("an exercise without entries opens at the block's starting tempo", async ({ page }) => {
  await openPractice(page);
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "70");
  await expect(page.locator("#metronome-origin")).not.toBeEmpty();
  await practiceItems(page).nth(1).click();
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "60");
  await expect(page.locator("#metronome-target")).toContainText("80");
});

test("keeps playing between metronome blocks and stops on a block without it", async ({ page }) => {
  await openPractice(page);
  await page.locator("#metronome-toggle").click();
  await practiceItems(page).nth(1).click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  await practiceItems(page).nth(2).click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "off");
  await practiceItems(page).nth(0).click();
  await expect(page.locator("#metronome-toggle")).toHaveAttribute("aria-pressed", "false");
});
