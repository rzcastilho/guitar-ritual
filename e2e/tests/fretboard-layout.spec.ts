import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { openNewWithFretboard, pickMode, pickRegion } from "../support/fretboard";
import { expectNoPageHScroll } from "../support/layout";

// US6: narrow screens scroll the board and grid inside their own boxes; touch targets (quickstart § 3 step 6).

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
      if (width === 320) expect(scrolls, "the box scrolls on its own").toBe(true);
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
