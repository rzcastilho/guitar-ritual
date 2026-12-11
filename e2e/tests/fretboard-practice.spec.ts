import { test, expect } from "@playwright/test";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import { addFromLibrary, createExercise, openPlan } from "../support/plans";

// US5: the fretboard diagram in the practice session (quickstart § 3 step 5).

test.use({ timezoneId: "America/Sao_Paulo" });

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

const FRETS = /(Frets|Casas) 0–17/;

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
});

test("the Plan chip persists across reload", async ({ page }) => {
  await createExercise(page, { name: "Escalas maiores", duration: "15" });
  await openPlan(page);
  await page.locator("#create-plan").click();
  await expect(page.locator("#day-1")).toBeVisible();
  await page.locator("#day-3-select").click();
  await addFromLibrary(page, "Escalas maiores");

  await page.locator("#block-fretboard").click();
  await expect(page.locator("#block-fretboard")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);

  await page.reload();
  await page.locator("#day-3 .plan-block button").first().click();
  await expect(page.locator("#block-fretboard")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#block-metronome")).toHaveAttribute("aria-pressed", "false");
});

test("the session tab shows the whole-neck diagram, offline block switching changes nothing", async ({ page, context }) => {
  await seedPlan(page, [
    { day: 2, count: 1, duration_minutes: 10, tools: ["fretboard_scales"], fretboard: SCALE },
    { day: 2, count: 1, duration_minutes: 10, tools: ["fretboard_scales"] },
  ]);
  await openPractice(page);

  await expect(page.locator("#practice-tool-single")).toHaveAttribute("data-tool", "fretboard_scales");
  const board = page.locator("#practice-fretboard");
  await expect(board).toHaveAttribute("role", "img");
  await expect(page.locator("#practice-fretboard-legend")).toBeVisible();
  await expect(page.locator("#practice-fretboard-frets")).toHaveText(FRETS);
  const before = await board.innerHTML();

  await context.setOffline(true);
  const requests: string[] = [];
  page.on("request", (request) => requests.push(request.url()));
  await page.locator("#practice-blocks > li button").nth(1).click();
  await expect(page.locator("#practice-fretboard-empty")).toBeVisible();
  await page.locator("#practice-blocks > li button").nth(0).click();
  await expect(page.locator("#practice-fretboard")).toBeVisible();
  expect(await page.locator("#practice-fretboard").innerHTML()).toBe(before);
  // Switching saves the focus checkpoint, but the diagram itself asks for nothing.
  expect(requests.filter((url) => !url.endsWith("/practice/facts"))).toEqual([]);
  await context.setOffline(false);
});

test("a Blank exercise shows the notice with the edit link", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["fretboard_scales"] }]);
  await openPractice(page);

  await expect(page.locator("#practice-fretboard")).toHaveCount(0);
  await expect(page.locator("#practice-fretboard-empty")).toBeVisible();
  await expect(page.locator("#practice-fretboard-edit")).toHaveAttribute("href", /\/exercises\/.+/);
});

test("with the tool off there is no tab", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, fretboard: SCALE }]);
  await openPractice(page);

  await expect(page.locator("[data-tool=fretboard_scales]")).toHaveCount(0);
  await expect(page.locator("#practice-fretboard")).toHaveCount(0);
});

test("a chord on one string states the cropped fret range in the session", async ({ page }) => {
  await seedPlan(page, [
    {
      day: 2,
      count: 1,
      duration_minutes: 10,
      tools: ["fretboard_scales"],
      fretboard: { ...SCALE, mode: "chord", strings: [true, false, false, false, false, false] },
    },
  ]);
  await openPractice(page);

  await expect(page.locator("#practice-fretboard")).toBeVisible();
  await expect(page.locator("#practice-fretboard-frets")).toHaveText(/(Frets|Casas) 0–15/);
});

// 023 US4: the session crops to the stored region and works offline.

test("the session shows the cropped window of the stored region, offline", async ({ page, context }) => {
  const region = { kind: "frets", from: 5, to: 8, shape: "E", position: 1 };
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["fretboard_scales"], fretboard: { ...SCALE, region } }]);
  await openPractice(page);

  await context.setOffline(true);
  await expect(page.locator("#practice-fretboard")).toBeVisible();
  await expect(page.locator("#practice-fretboard-frets")).toHaveText(/(Frets|Casas) 5–9/);
  await context.setOffline(false);
});

test("a manual drawing shows cropped with its name caption, offline after load", async ({ page, context }) => {
  await seedPlan(page, [
    {
      day: 2,
      count: 1,
      duration_minutes: 10,
      tools: ["fretboard_scales"],
      fretboard: {
        ...SCALE,
        mode: "manual",
        name: "Box 1",
        marks: [
          { string: 6, fret: 5, type: "root" },
          { string: 5, fret: 7, type: "third" },
        ],
      },
    },
  ]);
  await openPractice(page);
  await context.setOffline(true);

  await expect(page.locator("#practice-fretboard")).toHaveAttribute("role", "img");
  await expect(page.locator("#practice-fretboard-name")).toContainText("Box 1 · 2");
  await expect(page.locator("#practice-fretboard [data-mark]")).toHaveCount(2);
  await expect(page.locator("#practice-fretboard-legend")).toBeVisible();
  await expect(page.locator("#practice-fretboard-empty")).toHaveCount(0);
});
