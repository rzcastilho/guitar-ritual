import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { activate, openNewWithFretboard, pickMode, pickRegion } from "../support/fretboard";
import { expectNoPageHScroll } from "../support/layout";
import { TUESDAY_NOON, openPractice, seedPlan } from "../support/practice";

// US6: narrow screens scroll the board inside its own box and stack the degree grid one row per
// degree (#52); touch targets (quickstart § 3 step 6).

for (const width of [320, 1440]) {
  test(`at ${width} the page does not overflow and targets are 44 or more`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openNewWithFretboard(page);
    await pickMode(page, "both");
    await expect(page.locator("#fretboard-board")).toBeVisible();

    await expectNoPageHScroll(page);

    const board = page.locator("#fretboard-board");
    const grid = page.locator("#fretboard-degrees .degree-scroll");
    for (const box of [board, grid]) {
      const { scrolls, fits } = await box.evaluate((el) => ({
        scrolls: el.scrollWidth > el.clientWidth,
        fits: el.getBoundingClientRect().right <= window.innerWidth + 1,
      }));
      expect(fits, "the box stays inside the viewport").toBe(true);
      if (width === 320) expect(scrolls, "the box scrolls on its own").toBe(box === board);
    }

    // Every control reaches 44 px, except the board positions (they are not controls).
    const small = await page
      .locator("#fretboard-editor button, #fretboard-editor select")
      .evaluateAll((nodes) =>
        nodes
          .map((n) => ({ id: n.id, r: n.getBoundingClientRect() }))
          .filter(({ r }) => r.width > 0 && r.height > 0 && (r.width < 44 || r.height < 44))
          .map(({ id, r }) => `${id}: ${Math.round(r.width)}x${Math.round(r.height)}`),
      );
    expect(small).toEqual([]);
  });
}

// US5 / SC-006: every region kind fits 320 pt, scrolls inside its own box and keeps 44 pt targets.
for (const kind of ["frets", "caged", "nps"] as const) {
  test(`at 320 the ${kind} region controls fit, scroll in their box and keep 44 pt targets`, async ({ page }) => {
    await page.setViewportSize({ width: 320, height: 900 });
    await signInFresh(page);
    await openNewWithFretboard(page);
    await pickMode(page, "scale");
    await page.locator("#fretboard-scale").selectOption("minor_pentatonic");
    await pickRegion(page, kind);

    await expectNoPageHScroll(page);

    const report = await page.evaluate(() => {
      const field = document.querySelector("#fretboard-region-field") as HTMLElement;
      const container = document.querySelector("#fretboard-editor") as HTMLElement;
      const f = field.getBoundingClientRect();
      const c = container.getBoundingClientRect();
      const small = Array.from(field.querySelectorAll("button, input, select"))
        .map((n) => ({ id: n.id, r: n.getBoundingClientRect() }))
        .filter(({ r }) => r.width > 0 && r.height > 0 && (r.width < 44 || r.height < 44))
        .map(({ id, r }) => `${id}: ${Math.round(r.width)}x${Math.round(r.height)}`);
      return { left: f.left - c.left, right: c.right - f.right, small, viewport: f.right <= window.innerWidth + 1 };
    });
    expect(report.viewport, "the region block stays inside the viewport").toBe(true);
    expect(Math.abs(report.left), "region block aligned with the container").toBeLessThanOrEqual(1);
    expect(report.right).toBeGreaterThanOrEqual(-1);
    expect(report.small).toEqual([]);
  });
}

// US6 (024): Manual mode from 320 to 1920.
for (const width of [320, 768, 1440, 1920]) {
  test(`at ${width} the Manual toolbar fits, wraps and keeps 44 pt targets`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openNewWithFretboard(page);
    await pickMode(page, "manual");
    await activate(page, 6, 5);
    await expect(page.locator("#fretboard-manual")).toBeVisible();

    await expectNoPageHScroll(page);

    const report = await page.evaluate(() => {
      const box = document.querySelector("#fretboard-manual") as HTMLElement;
      const container = document.querySelector("#fretboard-editor") as HTMLElement;
      const b = box.getBoundingClientRect();
      const c = container.getBoundingClientRect();
      const small = Array.from(container.querySelectorAll("button, input, select"))
        .map((n) => ({ id: n.id, r: n.getBoundingClientRect() }))
        .filter(({ r }) => r.width > 0 && r.height > 0 && (r.width < 44 || r.height < 44))
        .map(({ id, r }) => `${id}: ${Math.round(r.width)}x${Math.round(r.height)}`);
      return { left: b.left - c.left, right: c.right - b.right, small, viewport: b.right <= window.innerWidth + 1 };
    });
    expect(report.viewport, "the toolbar stays inside the viewport").toBe(true);
    expect(Math.abs(report.left), "toolbar aligned with the container").toBeLessThanOrEqual(1);
    expect(report.right).toBeGreaterThanOrEqual(-1);
    expect(report.small).toEqual([]);
  });
}

// The session material well with a manual drawing named with 60 characters.
for (const width of [320, 1440]) {
  test(`at ${width} the session caption of a 60 character name wraps inside the panel`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
    await seedPlan(page, [
      {
        day: 2,
        count: 1,
        duration_minutes: 10,
        fretboard: {
          mode: "manual", root: 9, scale: "major", chord: "major", chord_root: 0, extras: [], highlights: [0],
          strings: [true, true, true, true, true, true], label: "note", mirrored: false,
          marks: [{ string: 6, fret: 5, type: "root" }, { string: 5, fret: 7, type: "fifth" }],
          name: "W".repeat(60),
        },
      },
    ]);
    await openPractice(page);
    await expect(page.locator("#practice-fretboard")).toBeVisible();
    await expect(page.locator("#practice-fretboard-name")).toBeVisible();

    await expectNoPageHScroll(page);

    const report = await page.evaluate(() => {
      const caption = document.querySelector("#practice-fretboard-name") as HTMLElement;
      const panel = (caption.closest("#practice-fretboard-host") ?? caption.parentElement) as HTMLElement;
      const main = (document.querySelector("main") ?? document.body) as HTMLElement;
      const c = caption.getBoundingClientRect();
      const p = panel.getBoundingClientRect();
      const m = main.getBoundingClientRect();
      return {
        insidePanel: c.left >= p.left - 1 && c.right <= p.right + 1,
        insideViewport: c.right <= window.innerWidth + 1,
        wraps: caption.scrollWidth <= caption.clientWidth + 1,
        panelLeft: p.left - m.left,
        panelRight: m.right - p.right,
      };
    });
    expect(report.insidePanel, "the caption stays inside the panel").toBe(true);
    expect(report.insideViewport).toBe(true);
    expect(report.wraps, "the caption wraps instead of overflowing").toBe(true);
    expect(report.panelLeft, "the panel stays inside the page container").toBeGreaterThanOrEqual(-1);
    expect(report.panelRight).toBeGreaterThanOrEqual(-1);
  });
}

// 045 M12: a plain scale keeps hollow notes; the layer style belongs to a chord drawn over a scale.
test("M12 plain scale notes are hollow and the layer style returns under a highlighted chord", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await signInFresh(page);
  await openNewWithFretboard(page);
  await pickMode(page, "scale");
  const board = page.locator("#fretboard-board .fretboard");
  await expect(board).toHaveAttribute("data-chord-highlight", "false");
  const note = page.locator('#fretboard-board .fb-cell[data-kind="scale"][data-highlighted="false"] .fb-note').first();
  await expect(note).toBeVisible();
  const read = () => note.evaluate((e) => ({ fill: getComputedStyle(e).backgroundColor, border: getComputedStyle(e).borderTopColor, size: e.getBoundingClientRect().width }));
  const plain = await read();

  await pickMode(page, "both");
  await expect(board).toHaveAttribute("data-chord-highlight", "true");
  const layered = await page
    .locator('#fretboard-board .fb-cell[data-kind="scale"][data-highlighted="false"] .fb-note')
    .first()
    .evaluate((e) => ({ fill: getComputedStyle(e).backgroundColor, size: e.getBoundingClientRect().width }));
  expect(layered.fill).not.toBe(plain.fill);
  expect(layered.size).toBeLessThan(plain.size);
});
