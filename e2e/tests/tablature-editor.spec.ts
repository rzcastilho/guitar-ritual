import { test, expect } from "@playwright/test";
import { fillExercise, saveExercise, signInFresh } from "../support/exercises";
import { expectNoPageHScroll } from "../support/layout";
import { cell, expectTablatureControlsLargeEnough, openNewWithStaff, selectCell, storedTablature } from "../support/tablature";

// US1: write tablature in the exercise editor (quickstart § 3 steps 1-3).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("a blank six-string staff of two 4/4 measures is always shown", async ({ page }) => {
  await openNewWithStaff(page);

  await expect(page.locator("#tablature-staff .tab-line")).toHaveCount(1);
  await expect(page.locator("#tablature-staff .tab-row")).toHaveCount(6);
  await expect(page.locator("#tablature-staff .tab-row[data-string='1'] .tab-cell")).toHaveCount(32);
  await expect(page.locator("#tablature-staff .tab-string-name")).toHaveText(["e", "B", "G", "D", "A", "E"]);
  await expect(page.locator("#summary-tablature-state")).toHaveText(/Blank|Em branco/);
});

test("select string 3, position 1, type 12, save, reopen: the note is there", async ({ page }) => {
  await openNewWithStaff(page);
  await fillExercise(page, { name: "Twelve" });

  await selectCell(page, 3, 1);
  await page.keyboard.type("12");
  await expect(cell(page, 3, 1)).toHaveText("12");
  await expect(page.locator("#summary-tablature-state")).toHaveText(/Written|Escrita/);
  await saveExercise(page);

  await page.reload();
  await expect(page.locator("#tablature-staff .tab-cell")).not.toHaveCount(0);
  await expect(cell(page, 3, 1)).toHaveText("12");
  await expect(cell(page, 3, 2)).toHaveText("");
});

test("two-digit rule, arrows, erase and the number pad", async ({ page }) => {
  await openNewWithStaff(page);
  await selectCell(page, 2, 3);

  await page.keyboard.type("25");
  await expect(cell(page, 2, 3)).toHaveText("5");

  await page.keyboard.press("ArrowRight");
  await expect(cell(page, 2, 4)).toBeFocused();
  await page.keyboard.press("ArrowDown");
  await expect(cell(page, 3, 4)).toBeFocused();
  await page.keyboard.type("0");
  await expect(cell(page, 3, 4)).toHaveText("0");
  await page.keyboard.press("Backspace");
  await expect(cell(page, 3, 4)).toHaveText("");

  await page.locator("#tablature-digit-1").click();
  await page.locator("#tablature-digit-7").click();
  await expect(cell(page, 3, 4)).toHaveText("17");
  await page.locator("#tablature-erase").click();
  await expect(cell(page, 3, 4)).toHaveText("");

  await page.locator("#tablature-next").click();
  await expect(cell(page, 3, 5)).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#tablature-status")).toContainText(/measure 1|compasso 1/);
});

test("measures grow to 16 with a limit message and shrink back to 1", async ({ page }) => {
  await openNewWithStaff(page);
  const add = page.locator("#tablature-add-measure");

  await expect(page.locator("#tablature-limit")).toBeHidden();
  for (let i = 0; i < 14; i++) await add.click();
  await expect(page.locator("#tablature-staff .tab-line")).toHaveCount(8);
  await expect(add).toBeDisabled();
  await expect(page.locator("#tablature-limit")).toBeVisible();

  const remove = page.locator("#tablature-remove-measure");
  for (let i = 0; i < 15; i++) await remove.click();
  await expect(remove).toBeDisabled();
  await expect(page.locator("#tablature-staff .tab-line")).toHaveCount(1);
  expect((await storedTablature(page)).measures).toBe(1);
});

test("Clear asks first when there are notes, and not when there are none", async ({ page }) => {
  await openNewWithStaff(page);

  await page.locator("#tablature-clear").click();
  await expect(page.locator("#tablature-clear-dialog")).not.toBeVisible();

  await selectCell(page, 1, 1);
  await page.keyboard.type("3");
  await page.locator("#tablature-clear").click();
  await expect(page.locator("#tablature-clear-dialog")).toBeVisible();
  await page.locator("#tablature-clear-cancel").click();
  expect((await storedTablature(page)).notes).toHaveLength(1);

  await page.locator("#tablature-clear").click();
  await page.locator("#tablature-clear-continue").click();
  await expect(cell(page, 1, 1)).toHaveText("");
  expect((await storedTablature(page)).notes).toHaveLength(0);
});

for (const width of [320, 1440]) {
  test(`layout at ${width} wide: the well scrolls, the page does not`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await openNewWithStaff(page);
    for (let i = 0; i < 14; i++) await page.locator("#tablature-add-measure").click();

    await expectNoPageHScroll(page);
    await expectTablatureControlsLargeEnough(page);

    // every line holds two measures
    const counts = await page.locator("#tablature-staff .tab-line").evaluateAll((lines) =>
      lines.map((l) => l.querySelectorAll(".tab-row[data-string='1'] .tab-cell").length),
    );
    expect(counts).toEqual(Array(8).fill(32));

    if (width === 320) {
      const well = page.locator("#tablature-well");
      const scrolls = await well.evaluate((e) => e.scrollWidth > e.clientWidth);
      expect(scrolls).toBe(true);
    }

    // the last cell is reachable by scrolling the well
    await cell(page, 6, 256).scrollIntoViewIfNeeded();
    await expect(cell(page, 6, 256)).toBeInViewport();
    await expectNoPageHScroll(page);
  });
}

test("a lone last measure keeps the width of the measures above and its string stops at its end (#114)", async ({ page }) => {
  await openNewWithStaff(page);
  await page.locator("#tablature-add-measure").click();

  const box = (string: number, position: number) => cell(page, string, position).boundingBox();
  const first = await box(1, 1);
  const lone = await box(1, 33);
  expect(first).not.toBeNull();
  expect(lone).not.toBeNull();
  expect(lone!.x).toBeCloseTo(first!.x, 0);
  expect(lone!.width).toBeCloseTo(first!.width, 0);

  // the row's string line stops where the lone measure ends: half the width of a full line's
  const widths = await page.locator("#tablature-staff .tab-line").evaluateAll((lines) =>
    lines.map((l) => {
      const row = l.querySelector<HTMLElement>(".tab-row[data-string='1']")!;
      const last = row.lastElementChild!.getBoundingClientRect();
      return Math.round(last.right - row.getBoundingClientRect().left);
    }),
  );
  expect(widths[1]).toBeLessThan(widths[0]);
});

test("the string stays visible between notes: only the fret glyph is masked (#114)", async ({ page }) => {
  await openNewWithStaff(page);
  for (const [position, fret] of [[1, "1"], [2, "2"], [3, "3"], [4, "4"]] as const) {
    await selectCell(page, 3, position);
    await page.keyboard.type(fret);
  }

  // Typing keeps the last cell selected and the click leaves the pointer over it, and a selected or
  // hovered cell keeps its own highlight: move both off the run before checking the colours.
  await selectCell(page, 1, 10);
  await page.mouse.move(0, 0);

  for (const position of [1, 2, 3, 4]) {
    const note = cell(page, 3, position);
    await expect(note).not.toHaveAttribute("aria-pressed", "true");
    await expect(note).toHaveClass(/tab-cell--note/);
    await expect(note).toHaveCSS("background-color", "rgba(0, 0, 0, 0)");
    const masks = await note.locator(".tab-fret").evaluate((e) => getComputedStyle(e).backgroundColor !== "rgba(0, 0, 0, 0)");
    expect(masks).toBe(true);
  }
});

test("a selected note's glyph mask follows the selection highlight (#114)", async ({ page }) => {
  await openNewWithStaff(page);
  await selectCell(page, 3, 1);
  await page.keyboard.type("5");

  const note = cell(page, 3, 1);
  await expect(note).toHaveAttribute("aria-pressed", "true");
  // the cell's background eases in, so poll until it settles on the highlight
  await expect
    .poll(() =>
      note.evaluate((e) => getComputedStyle(e.querySelector(".tab-fret")!).backgroundColor === getComputedStyle(e).backgroundColor),
    )
    .toBe(true);
});

test("a keystroke reaches the screen in under 100 ms", async ({ page }) => {
  await openNewWithStaff(page);
  await selectCell(page, 3, 1);

  const elapsed = await page.evaluate(async () => {
    const target = document.getElementById("tab-cell-3-1") as HTMLElement;
    const start = performance.now();
    target.dispatchEvent(new KeyboardEvent("keydown", { key: "7", bubbles: true, cancelable: true }));
    await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
    return { ms: performance.now() - start, text: target.textContent };
  });
  expect(elapsed.text).toBe("7");
  expect(elapsed.ms).toBeLessThan(100);
});
