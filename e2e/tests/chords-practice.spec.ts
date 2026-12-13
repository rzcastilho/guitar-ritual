import { test, expect } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import type { StoredChord } from "../support/chords";

// 041 US2: chords and the fretboard are session material, with no tool switched on.

test.use({ timezoneId: "America/Sao_Paulo" });

const AM: StoredChord = {
  name: "Am",
  starting_fret: 1,
  strings: [
    { state: "muted" },
    { state: "open" },
    { state: "fretted", row: 2, finger: 2 },
    { state: "fretted", row: 2, finger: 3 },
    { state: "fretted", row: 1, finger: 1 },
    { state: "open" },
  ],
  barre: null,
};
const C: StoredChord = { ...AM, name: "C" };

const SCALE = {
  mode: "scale",
  root: 0,
  scale: "major",
  chord: "major",
  chord_root: 0,
  extras: [],
  highlights: [0],
  strings: [true, true, true, true, true, true],
  label: "interval",
  mirrored: false,
};

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

test("chords and fretboard appear in the material card, in order, with no tool", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, chords: [AM, C], fretboard: SCALE }]);
  await openPractice(page);

  await expect(page.locator("#practice-material")).toBeVisible();
  const boxes = page.locator("#practice-chords .chord-box--session");
  await expect(boxes).toHaveCount(2);
  for (const index of [0, 1]) await expect(boxes.nth(index)).toHaveAttribute("role", "img");
  await expect(page.locator("#practice-chords .chord-box__name")).toHaveText(["Am", "C"]);
  await expect(page.locator("#practice-fretboard")).toBeVisible();

  const order = await page.evaluate(() =>
    ["practice-chords", "practice-fretboard-host"].map((id) => {
      const node = document.getElementById(id)!;
      return node.getBoundingClientRect().top;
    }),
  );
  expect(order[0]).toBeLessThan(order[1]!);
  await expect(page.locator("#practice-tool-wells, [data-tool=fretboard_scales]")).toHaveCount(0);
});

test("a block with neither chords nor a diagram has no such blocks", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10 }]);
  await openPractice(page);

  await expect(page.locator("#practice-chords")).toHaveCount(1);
  await expect(page.locator("#practice-chords")).toBeHidden();
  await expect(page.locator("#practice-fretboard")).toHaveCount(0);
  await expect(page.locator("#practice-material")).toBeHidden();
});

test("chords alone show the card without a fretboard block", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, chords: [AM] }]);
  await openPractice(page);

  await expect(page.locator("#practice-chords")).toBeVisible();
  await expect(page.locator("#practice-fretboard-host")).toBeHidden();
});

test("chords work offline and have no horizontal overflow at 320", async ({ page, context }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, chords: [AM, C, { ...AM, name: "Dm" }, { ...AM, name: "Em" }], fretboard: SCALE }]);
  await openPractice(page);
  await context.setOffline(true);

  await expect(page.locator("#practice-chords .chord-box--session")).toHaveCount(4);
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth);
  expect(overflow).toBe(false);
  await context.setOffline(false);
});

test("axe finds no violations with chords and the fretboard as material", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, chords: [AM, C], fretboard: SCALE }]);
  await openPractice(page);
  await expect(page.locator("#practice-chords")).toBeVisible();
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
});

// 042 US3: the session control is view-only.

const AM_ROOTED: StoredChord = { ...AM, root: "A", variation: "m" };

test("the session control changes every box, leaves the exercise alone and resets on reload", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, chords: [AM_ROOTED, { ...AM_ROOTED, name: "Am again" }], chord_label_mode: "notes" }]);
  await openPractice(page);

  const flat3 = page.locator("#practice-chords .chord-box--session svg text", { hasText: "♭3" });
  await expect(page.locator("#practice-chords-labels-notes")).toHaveAttribute("aria-pressed", "true");
  await expect(flat3).toHaveCount(0);

  await page.locator("#practice-chords-labels-intervals").click();
  await expect(page.locator("#practice-chords-labels-intervals")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#practice-chords .chord-box--session")).toHaveCount(2);
  expect(await flat3.count()).toBeGreaterThanOrEqual(2);

  await page.reload();
  await openPractice(page);
  await expect(page.locator("#practice-chords-labels-notes")).toHaveAttribute("aria-pressed", "true");
  await expect(flat3).toHaveCount(0);
});

test("a stored intervals mode starts the session on intervals", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, chords: [AM_ROOTED], chord_label_mode: "intervals" }]);
  await openPractice(page);
  await expect(page.locator("#practice-chords-labels-intervals")).toHaveAttribute("aria-pressed", "true");
});

test("legacy chords (fingers, no root, no mode) read as notes in the session", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, chords: [AM] }]);
  await openPractice(page);
  await expect(page.locator("#practice-chords-labels-notes")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#practice-chords .chord-box--session")).toHaveCount(1);
});
