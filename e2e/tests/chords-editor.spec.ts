import { test, expect } from "@playwright/test";
import { fillExercise, saveExercise, signInFresh } from "../support/exercises";
import { customizeTemplate, loadTemplates, openLibrary, template } from "../support/templates";
import { addShape, cardNames, openNewWithChords, storedChords } from "../support/chords";

// US1 / SC-002: build, edit, reorder and remove chords, save, reload, and find them in order.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewWithChords(page);
});

test("shape, edit, add, save and reload keeps the chords in order", async ({ page }) => {
  await fillExercise(page, { name: "Open chords" });
  await addShape(page, "C", "maj");
  await addShape(page, "G", "maj");

  await page.locator("#chord-card-1-edit").click();
  await expect(page.locator("#chord-draft-heading")).toContainText("G");
  await page.locator("#chord-name").fill("G5");
  await page.locator("#chord-add").click();
  expect(await cardNames(page)).toEqual(["C", "G5"]);

  await saveExercise(page);
  await page.reload();
  await expect(page.locator("#chord-box")).toBeVisible();

  expect(await cardNames(page)).toEqual(["C", "G5"]);
  expect((await storedChords(page)).map((c) => c.name)).toEqual(["C", "G5"]);
  await expect(page.locator("#summary-chords-state")).toContainText("2");
});

test("A + Minor 7th gives Am7, a shape fills the box, and a custom name has a way back", async ({ page }) => {
  await page.locator("#chord-root").selectOption("A");
  await page.locator("#chord-variation").selectOption("m7");
  await expect(page.locator("#chord-name")).toHaveValue("Am7");
  await expect(page.locator("#chord-shapes button").first()).toBeVisible();
  await expect(page.locator("#chord-shape-1")).toHaveAttribute("aria-pressed", "false");
  await page.locator("#chord-shape-1").click(); // the fret 5 barre shape
  await expect(page.locator("#chord-shape-1")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#chord-fret-value")).toHaveText("5");
  await expect(page.locator("#chord-name")).toHaveValue("Am7");

  await page.locator("#chord-name").fill("Am7 (high)");
  await page.locator("#chord-variation").selectOption("m");
  await expect(page.locator("#chord-name")).toHaveValue("Am7 (high)");
  await expect(page.locator("#chord-fret-value")).toHaveText("5");
  await page.locator("#chord-name-auto").click();
  await expect(page.locator("#chord-name")).toHaveValue("Am");
  await expect(page.locator("#chord-name-auto")).toBeHidden();

  await page.locator("#chord-reset").click();
  await expect(page.locator("#chord-root")).toHaveValue("A");
  await expect(page.locator("#chord-variation")).toHaveValue("m");
});

test("a barre chord and a chord above the first fret persist", async ({ page }) => {
  await fillExercise(page, { name: "Barres" });
  await addShape(page, "F", "maj");
  await addShape(page, "B", "m", 1);
  await saveExercise(page);
  await page.reload();
  await expect(page.locator("#chord-box")).toBeVisible();

  const [f, bm] = await storedChords(page);
  expect(f.barre).toEqual({ row: 1, from: 6 });
  expect(bm).toMatchObject({ name: "Bm", root: "B", variation: "m", barre: { row: 2, from: 5 } });
});

test("a chord drawn by hand, with a finger and a barre, is stored as drawn", async ({ page }) => {
  await fillExercise(page, { name: "By hand" });
  await page.locator("#chord-name").fill("Cadd9");
  await page.locator("#chord-fret-up").click();
  await page.locator("#chord-marker-6").click(); // muted -> open
  await page.locator("#chord-cell-5-3").click();
  await page.locator("#chord-finger-3").click();
  await page.locator("#chord-barre").click();
  await page.locator("#chord-barre-from-4").click();
  await page.locator("#chord-barre-fret-2").click();
  await page.locator("#chord-add").click();

  const [chord] = await storedChords(page);
  expect(chord).toMatchObject({ name: "Cadd9", starting_fret: 2, barre: { row: 2, from: 4 } });
  expect(chord.strings[0]).toEqual({ state: "open" });
  expect(chord.strings[1]).toEqual({ state: "fretted", row: 3, finger: 3 });
});

test("reorder and remove", async ({ page }) => {
  for (const root of ["C", "G", "D"]) await addShape(page, root, "maj");
  await page.locator("#chord-card-2-before").click();
  expect(await cardNames(page)).toEqual(["C", "D", "G"]);
  await expect(page.locator("#chord-card-0-before")).toBeDisabled();
  await page.locator("#chord-card-1-remove").click();
  expect(await cardNames(page)).toEqual(["C", "G"]);
  expect((await storedChords(page)).map((c) => c.name)).toEqual(["C", "G"]);
});

test("one error at a time, name first, announced in the alert region", async ({ page }) => {
  await page.locator("#chord-name").fill("");
  await page.locator("#chord-add").click();
  await expect(page.locator("#chord-error")).toHaveText(/nome/i);
  await page.locator("#chord-name").fill("Am7");
  await expect(page.locator("#chord-error")).toBeHidden();
  await page.locator("#chord-add").click();
  await expect(page.locator("#chord-error")).toBeVisible();
  await page.locator("#chord-cell-1-1").click();
  await expect(page.locator("#chord-error")).toBeHidden();
  expect(await storedChords(page)).toEqual([]);
});

test("a draft never added is discarded by Save and reload", async ({ page }) => {
  await fillExercise(page, { name: "Draft only" });
  await page.locator("#chord-name").fill("Unsaved");
  await page.locator("#chord-cell-3-2").click();
  await saveExercise(page);
  await page.reload();
  await expect(page.locator("#chord-box")).toBeVisible();
  expect(await storedChords(page)).toEqual([]);
  await expect(page.locator("#chord-name")).toHaveValue("C");
});

test("Add is disabled at 12 chords with the limit hint, and editing stays possible", async ({ page }) => {
  for (let i = 0; i < 12; i++) await addShape(page, "E", "m", 0, `E${i}`);
  await expect(page.locator("#chord-add")).toBeDisabled();
  await expect(page.locator("#chord-limit")).toBeVisible();
  await page.locator("#chord-card-0-edit").click();
  await expect(page.locator("#chord-add")).toBeEnabled();
  await expect(page.locator("#chord-limit")).toBeHidden();
});

test("the label mode marks the exercise unsaved and Save stores it (042 US3)", async ({ page }) => {
  await fillExercise(page, { name: "Intervals" });
  await addShape(page, "A", "m");
  await saveExercise(page);

  await expect(page.locator("#chord-labels-notes")).toHaveAttribute("aria-pressed", "true");
  await page.locator("#chord-labels-intervals").click();
  await expect(page.locator("#chord-labels-intervals")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#exercise_chord_label_mode")).toHaveValue("intervals");

  // Leaving now asks first; switching back clears the unsaved state.
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
  await page.locator("#unsaved-stay").click();

  await saveExercise(page);
  await page.reload();
  await expect(page.locator("#chord-box")).toBeVisible();
  await expect(page.locator("#chord-labels-intervals")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#exercise_chord_label_mode")).toHaveValue("intervals");
  await expect(page.locator("#chord-cards .chord-box svg text", { hasText: "♭3" }).first()).toBeVisible();
});

test("drawing 332010 on C major is recognized as C/G and Use adopts it", async ({ page }) => {
  const draw: [number, number | "open"][] = [[6, 3], [5, 3], [4, 2], [3, "open"], [2, 1], [1, "open"]];
  for (const [string, fret] of draw) {
    if (fret === "open") await page.locator(`#chord-marker-${string}`).click();
    else await page.locator(`#chord-cell-${string}-${fret}`).click();
  }
  await expect(page.locator("#chord-heard")).toContainText("C/G");
  await page.locator("#chord-heard-use").click();
  await expect(page.locator("#chord-name")).toHaveValue("C/G");
  await expect(page.locator("#chord-root")).toHaveValue("C");
  await expect(page.locator("#chord-heard-use")).toBeHidden();
  await page.locator("#chord-name-auto").click();
  await expect(page.locator("#chord-name")).toHaveValue("C");
});

// 042 US5: a chord stored before the root existed (no root, numeric fingers) keeps working.
test("a legacy chord opens in notes mode with fingers below, Edit offers C major and the recognized chord, and it re-saves", async ({ page, request }) => {
  const name = `Legacy ${Date.now()}`;
  const legacy = {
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
  await loadTemplates(request, [template(`legacy-${Date.now()}`, name, { chords: [legacy] })]);
  await openLibrary(page);
  await customizeTemplate(page, name);

  await expect(page.locator("#chord-labels-notes")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#exercise_chord_label_mode")).toHaveValue("notes");
  expect(await cardNames(page)).toEqual(["Am"]);
  await expect(page.locator("#chord-cards .chord-card .chord-box__fingers", { hasText: "1" }).first()).toBeVisible();

  await page.locator("#chord-card-0-edit").click();
  await expect(page.locator("#chord-root")).toHaveValue("C");
  await expect(page.locator("#chord-variation")).toHaveValue("maj");
  await expect(page.locator("#chord-heard")).toContainText("Am");
  await page.locator("#chord-add").click();

  await saveExercise(page);
  await page.reload();
  await expect(page.locator("#chord-box")).toBeVisible();
  expect(await cardNames(page)).toEqual(["Am"]);
});
