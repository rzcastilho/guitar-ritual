import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { activate, marked, openNewWithFretboard, pickMark, pickMode, position, storedFretboard, storedMarks } from "../support/fretboard";

// US1: draw marks by hand (quickstart § 3).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewWithFretboard(page);
  await pickMode(page, "manual");
});

test("places a root and a third, lists them in the legend and removes the root", async ({ page }) => {
  await pickMark(page, "root");
  await activate(page, 6, 5);
  await pickMark(page, "third");
  await activate(page, 5, 4);

  await expect(position(page, 6, 5)).toHaveAttribute("data-mark", "root");
  await expect(position(page, 5, 4)).toHaveAttribute("data-mark", "third");
  await expect(position(page, 6, 5).locator(".fb-note")).not.toBeEmpty();
  await expect(page.locator("#fretboard-legend [data-mark]")).toHaveCount(2);
  expect(await storedMarks(page)).toEqual([
    { string: 5, fret: 4, type: "third" },
    { string: 6, fret: 5, type: "root" },
  ]);

  await pickMark(page, "root");
  await activate(page, 6, 5);
  await expect(position(page, 6, 5)).not.toHaveAttribute("data-mark", /.+/);
  await expect(page.locator("#fretboard-manual-announce")).toContainText(/Removed|Removid/i);
});

test("another type replaces the mark on the same fret", async ({ page }) => {
  await pickMark(page, "root");
  await activate(page, 3, 7);
  await pickMark(page, "fifth");
  await activate(page, 3, 7);
  await expect(position(page, 3, 7)).toHaveAttribute("data-mark", "fifth");
  expect(await storedMarks(page)).toHaveLength(1);
});

test("a string turned off fades its marks and brings them back", async ({ page }) => {
  await activate(page, 6, 5);
  await page.locator("#fretboard-string-6").click();
  await expect(page.locator('.fb-row[data-string="6"]')).toHaveAttribute("data-off", "true");
  await expect(position(page, 6, 5)).not.toHaveAttribute("data-mark", /.+/);
  await page.locator("#fretboard-string-6").click();
  await expect(position(page, 6, 5)).toHaveAttribute("data-mark", "note");
});

test("the keyboard places a mark and the note text changes with the label", async ({ page }) => {
  await page.locator("#fretboard-board").focus();
  await page.keyboard.press("Enter");
  await expect(position(page, 1, 0)).toHaveAttribute("data-mark", "note");
  const before = await position(page, 1, 0).locator(".fb-note").textContent();
  await page.locator("#fretboard-label-note").click();
  await expect(position(page, 1, 0).locator(".fb-note")).not.toHaveText(before ?? "");
  await page.locator("#fretboard-board").focus();
  await page.keyboard.press("Space");
  await expect(position(page, 1, 0)).not.toHaveAttribute("data-mark", /.+/);
});

test("mirroring reverses the arrow keys", async ({ page }) => {
  await page.locator("#fretboard-mirror").click();
  await page.locator("#fretboard-board").focus();
  await page.keyboard.press("ArrowLeft");
  await page.keyboard.press("Enter");
  await expect(position(page, 1, 1)).toHaveAttribute("data-mark", "note");
});

// US2: name the drawing (quickstart § 3).

test("the name is stored trimmed, shown in the status line and cut at 60 characters", async ({ page }) => {
  await activate(page, 6, 5);
  await activate(page, 5, 4);
  await page.locator("#fretboard-name").fill("  Box 1  ");
  await expect(page.locator("#fretboard-status")).toContainText("Box 1 · 2");
  expect(await storedFretboard(page)).toMatchObject({ name: "Box 1" });

  await page.locator("#fretboard-name").fill("x".repeat(70));
  await expect(page.locator("#fretboard-name")).toHaveValue("x".repeat(60));
  expect(await storedFretboard(page)).toMatchObject({ name: "x".repeat(60) });
});

test("an unnamed drawing shows the default name and no marks says so", async ({ page }) => {
  await expect(page.locator("#fretboard-status")).toContainText(/no notes marked|nenhuma nota marcada/i);
  await activate(page, 6, 5);
  await expect(page.locator("#fretboard-status")).toContainText(/Manual drawing|Desenho manual/);
});

// US3: start from the automatic configuration (quickstart § 3).

test("A minor pentatonic + Start keeps every scale note and accepts a new highlight", async ({ page }) => {
  await pickMode(page, "scale");
  await page.locator("#fretboard-root-9").click();
  await page.locator("#fretboard-scale").selectOption("minor_pentatonic");
  const shown = await marked(page).count();
  await pickMode(page, "manual");
  await page.locator("#fretboard-start").click();
  await expect(marked(page)).toHaveCount(shown);
  expect((await storedFretboard(page)) as Record<string, unknown>).toMatchObject({ mode: "manual", root: 9 });

  await pickMark(page, "highlight");
  await activate(page, 3, 8);
  await expect(position(page, 3, 8)).toHaveAttribute("data-mark", "highlight");
  expect(await storedMarks(page)).toHaveLength(shown + 1);
});

test("Chord after Scale starts from the chord", async ({ page }) => {
  await pickMode(page, "scale");
  await pickMode(page, "chord");
  const shown = await marked(page).count();
  await pickMode(page, "manual");
  await page.locator("#fretboard-start").click();
  await expect(marked(page)).toHaveCount(shown);
});

test("Start is disabled with a hint on a new exercise", async ({ page }) => {
  await expect(page.locator("#fretboard-start")).toHaveAttribute("aria-disabled", "true");
  await expect(page.locator("#fretboard-start-hint")).toBeVisible();
  await page.locator("#fretboard-start").click({ force: true });
  expect(await storedMarks(page)).toEqual([]);
});

test("Start asks before replacing marks and cancel keeps them", async ({ page }) => {
  await pickMode(page, "scale");
  await pickMode(page, "manual");
  await activate(page, 6, 5);
  await page.locator("#fretboard-start").click();
  await expect(page.locator("#fretboard-start-dialog")).toBeVisible();
  await page.locator("#fretboard-start-cancel").click();
  await expect(page.locator("#fretboard-start")).toBeFocused();
  expect(await storedMarks(page)).toHaveLength(1);

  await page.locator("#fretboard-start").click();
  await page.locator("#fretboard-start-confirm").click();
  expect((await storedMarks(page)).length).toBeGreaterThan(1);
});

// US4: clear the fretboard (quickstart § 3).

test("Clear removes every mark, keeps the name and marks the form as changed", async ({ page }) => {
  await expect(page.locator("#fretboard-clear")).toBeDisabled();
  await page.locator("#fretboard-name").fill("Box 1");
  await activate(page, 6, 5);
  await activate(page, 5, 4);
  await page.locator("#fretboard-clear").click();

  expect(await storedMarks(page)).toEqual([]);
  expect(await storedFretboard(page)).toMatchObject({ name: "Box 1" });
  await expect(page.locator("#fretboard-status")).toContainText(/no notes marked|nenhuma nota marcada/i);
  await expect(page.locator("#fretboard-legend [data-mark]")).toHaveCount(0);
  await expect(page.locator("#fretboard-manual-announce")).toContainText(/Cleared|removidas/);
  await expect(page.locator("#fretboard-clear")).toBeDisabled();
});

// US5: a tuning change keeps marks on their frets (quickstart § 3).

test("a tuning change keeps marks on their frets after confirming and changes nothing on cancel", async ({ page }) => {
  await page.locator("#fretboard-label-note").click();
  await activate(page, 6, 5);
  await expect(position(page, 6, 5)).toHaveText("A");
  const before = await storedMarks(page);

  await page.locator("#tablature-tuning-half_step_down").click();
  await expect(page.locator("#tablature-tuning-dialog")).toBeVisible();
  await page.locator("#tablature-tuning-cancel").click();
  await expect(page.locator("#tablature-tuning-standard")).toHaveAttribute("aria-pressed", "true");
  await expect(position(page, 6, 5)).toHaveText("A");

  await page.locator("#tablature-tuning-half_step_down").click();
  await page.locator("#tablature-tuning-continue").click();
  await expect(position(page, 6, 5)).toHaveText(/A♭|G♯/);
  expect(await storedMarks(page)).toEqual(before);
});

test("a tuning change without marks needs no confirmation", async ({ page }) => {
  await page.locator("#tablature-tuning-half_step_down").click();
  await expect(page.locator("#tablature-tuning-dialog")).toBeHidden();
  await expect(page.locator("#tablature-tuning-half_step_down")).toHaveAttribute("aria-pressed", "true");
});

// US6: every fret is accessible by keyboard alone (quickstart § 3).

test("keyboard only: Tab reaches every Manual control, then the board places and removes marks", async ({ page }) => {
  const activeId = () => page.evaluate(() => document.activeElement?.id ?? "");

  await page.locator("#fretboard-mode-manual").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#fretboard-mode-manual")).toHaveAttribute("aria-pressed", "true");

  const seen = new Set<string>();
  for (let i = 0; i < 60 && !seen.has("fretboard-board"); i++) {
    await page.keyboard.press("Tab");
    const info = await page.evaluate(() => {
      const el = document.activeElement as HTMLElement;
      const s = getComputedStyle(el);
      return { id: el.id, inEditor: !!el.closest("#fretboard-editor"), outline: s.outlineStyle !== "none" && parseFloat(s.outlineWidth) > 0 };
    });
    if (!info.inEditor) continue;
    expect(info.outline, `${info.id} shows focus`).toBe(true);
    seen.add(info.id);
  }
  for (const id of ["fretboard-root-0", "fretboard-name", "fretboard-start", "fretboard-mark-note", "fretboard-mark-root",
    "fretboard-mark-third", "fretboard-mark-fifth", "fretboard-mark-seventh", "fretboard-mark-highlight",
    "fretboard-string-1", "fretboard-string-6", "fretboard-label-note", "fretboard-mirror", "fretboard-board"]) {
    expect(seen.has(id), `Tab reached #${id}`).toBe(true);
  }
  expect(await activeId()).toBe("fretboard-board");

  // The board is one tab stop: Enter places the chosen mark, Space on the same fret removes it.
  await page.keyboard.press("Enter");
  await expect(position(page, 1, 0)).toHaveAttribute("data-mark", "note");
  await expect(page.locator("#fretboard-manual-announce")).toContainText(/Added|Adicionad/i);
  await page.keyboard.press("ArrowDown");
  await page.keyboard.press("ArrowRight");
  await page.keyboard.press("Space");
  await expect(position(page, 2, 1)).toHaveAttribute("data-mark", "note");
  await page.keyboard.press("Enter");
  await expect(position(page, 2, 1)).not.toHaveAttribute("data-mark", /.+/);

  // A mark type chosen with the keyboard applies on the board, and Clear works with Enter.
  await page.locator("#fretboard-mark-root").focus();
  await page.keyboard.press("Space");
  await expect(page.locator("#fretboard-mark-root")).toHaveAttribute("aria-pressed", "true");
  await page.locator("#fretboard-board").focus();
  await page.keyboard.press("Enter");
  await expect(position(page, 2, 1)).toHaveAttribute("data-mark", "root");
  await page.locator("#fretboard-clear").focus();
  await page.keyboard.press("Enter");
  expect(await storedMarks(page)).toEqual([]);
});
