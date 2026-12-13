import { test, expect } from "@playwright/test";
import { fillExercise, saveExercise, signInFresh } from "../support/exercises";
import { addPreset, cardNames, openNewWithChords, storedChords } from "../support/chords";

// US1 / SC-002: build, edit, reorder and remove chords, save, reload, and find them in order.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewWithChords(page);
});

test("preset, edit, add, save and reload keeps the chords in order", async ({ page }) => {
  await fillExercise(page, { name: "Open chords" });
  await addPreset(page, "C");
  await addPreset(page, "G");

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

test("a barre chord and a chord above the first fret persist", async ({ page }) => {
  await fillExercise(page, { name: "Barres" });
  await addPreset(page, "F");
  await addPreset(page, "Bm");
  await saveExercise(page);
  await page.reload();
  await expect(page.locator("#chord-box")).toBeVisible();

  const [f, bm] = await storedChords(page);
  expect(f.barre).toEqual({ row: 1, from: 6 });
  expect(bm).toMatchObject({ name: "Bm", starting_fret: 2, barre: { row: 1, from: 5 } });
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
  for (const preset of ["C", "G", "D"]) await addPreset(page, preset);
  await page.locator("#chord-card-2-before").click();
  expect(await cardNames(page)).toEqual(["C", "D", "G"]);
  await expect(page.locator("#chord-card-0-before")).toBeDisabled();
  await page.locator("#chord-card-1-remove").click();
  expect(await cardNames(page)).toEqual(["C", "G"]);
  expect((await storedChords(page)).map((c) => c.name)).toEqual(["C", "G"]);
});

test("one error at a time, name first, announced in the alert region", async ({ page }) => {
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
  await expect(page.locator("#chord-name")).toHaveValue("");
});

test("Add is disabled at 12 chords with the limit hint, and editing stays possible", async ({ page }) => {
  for (let i = 0; i < 12; i++) await addPreset(page, "Em", `E${i}`);
  await expect(page.locator("#chord-add")).toBeDisabled();
  await expect(page.locator("#chord-limit")).toBeVisible();
  await page.locator("#chord-card-0-edit").click();
  await expect(page.locator("#chord-add")).toBeEnabled();
  await expect(page.locator("#chord-limit")).toBeHidden();
});
