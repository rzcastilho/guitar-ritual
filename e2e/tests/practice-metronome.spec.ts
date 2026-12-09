import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, practiceItems, seedPlan, signInFresh } from "../support/practice";

// US1: an accurate on-device metronome in the tools panel, independent of the timer.

test.use({ timezoneId: "America/Sao_Paulo" });

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [
    { day: 2, count: 2, duration_minutes: 5, tools: ["metronome"], start_bpm: 100, target_bpm: 120 },
    { day: 2, count: 1, duration_minutes: 5 },
  ]);
  await openPractice(page);
});

test("shows the controls, off by default, at the block's starting tempo", async ({ page }) => {
  await expect(page.locator("#metronome")).toBeVisible();
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "100");
  await expect(page.locator("#metronome-toggle")).toHaveText("Ligar metrônomo");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "off");
  await expect(page.locator("#metronome-signature-4-4")).toBeChecked();
  await expect(page.locator("#metronome-indicator li")).toHaveCount(4);
  await expect(page.locator("#metronome-toggle")).not.toHaveAttribute("aria-pressed", /.*/);
  await expect(page.locator("#metronome-state")).toHaveCount(0);
});

test("steps the tempo and disables a step at the limit", async ({ page }) => {
  await page.locator("#metronome-step-p5").click();
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "105");
  await page.locator("#metronome-step-m1").click();
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "104");
  for (let i = 0; i < 27; i++) await page.locator("#metronome-step-p5").click();
  await page.locator("#metronome-step-p1").click();
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "240");
  await expect(page.locator("#metronome-step-p5")).toHaveAttribute("aria-disabled", "true");
});

test("tap tempo sets the tempo from the taps", async ({ page }) => {
  const tap = page.locator("#metronome-tap");
  for (let i = 0; i < 4; i++) {
    await tap.click();
    await page.waitForTimeout(500);
  }
  const bpm = Number(await page.locator("#metronome-bpm").getAttribute("data-bpm"));
  // Exact values are covered on synthetic timestamps in Vitest; here the taps must take effect.
  expect(bpm).not.toBe(100);
  expect(bpm).toBeGreaterThanOrEqual(40);
  expect(bpm).toBeLessThanOrEqual(240);
});

test("turns on, lights the indicator and keeps going independently of the timer", async ({ page }) => {
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  await expect(page.locator("#metronome-indicator li[data-current]")).toHaveCount(1);
  await expect(page.locator("#metronome-beat-text")).not.toBeEmpty();

  await page.locator("#practice-start").click();
  await page.locator("#practice-pause").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "on");
  await expect(page.locator("#metronome-toggle")).toHaveText("Parar metrônomo");

  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome", "off");
});

test("the signature is kept across metronome blocks; the indicator follows it", async ({ page }) => {
  await page.locator("#metronome-signature-6-8").check();
  await expect(page.locator("#metronome-indicator li")).toHaveCount(6);
  await expect(page.locator("#metronome-state")).toHaveCount(0);
  await practiceItems(page).nth(1).click();
  await expect(page.locator("#metronome-signature-6-8")).toBeChecked();
  await practiceItems(page).nth(2).click();
  await expect(page.locator("#metronome")).toHaveCount(0);
  await practiceItems(page).nth(0).click();
  await expect(page.locator("#metronome-signature-6-8")).toBeChecked();
});

test("the first click is two interactions from focusing the block", async ({ page }) => {
  await practiceItems(page).nth(1).click();
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-sound", "running");
});
