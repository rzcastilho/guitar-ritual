import { test, expect } from "@playwright/test";
import { fillExercise, openList, saveExercise, signInFresh } from "../support/exercises";
import { openNewWithFretboard, pickMode, pickRegion, setFret, storedFretboard } from "../support/fretboard";

// US4: Save, reopen, every choice restored (quickstart § 3 step 3).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

async function saveWithLayers(page: import("@playwright/test").Page, name: string) {
  await openNewWithFretboard(page);
  await fillExercise(page, { name });
  await pickMode(page, "both");
  await page.locator("#fretboard-root-9").click();
  await page.locator("#fretboard-scale").selectOption("minor_pentatonic");
  await page.locator("#fretboard-chord-root-0").click();
  await page.locator("#fretboard-chord").selectOption("maj7");
  await saveExercise(page);
}

test("save, reload: mode, roots, scale and chord are restored", async ({ page }) => {
  await saveWithLayers(page, "Layers");
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#fretboard-mode")).toBeVisible();

  await expect(page.locator("#fretboard-mode-both")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#fretboard-root-9")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#fretboard-chord-root-0")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#fretboard-scale")).toHaveValue("minor_pentatonic");
  await expect(page.locator("#fretboard-chord")).toHaveValue("maj7");
  expect(await storedFretboard(page)).toMatchObject({ mode: "both", root: 9, chord: "maj7" });
  await expect(page.locator("#summary-fretboard-state")).not.toHaveText("");
});

test("a change after reopening shows the leave guard; reverting clears it", async ({ page }) => {
  await saveWithLayers(page, "Guard");
  await page.reload();
  await expect(page.locator("#fretboard-mode")).toBeVisible();
  await expect(page.locator(".phx-connected")).toBeVisible();

  await page.locator("#fretboard-root-2").click();
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
  await page.locator("#unsaved-stay").click();

  await page.locator("#fretboard-root-9").click();
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
});

test("Blank + Save removes the diagram from the library row", async ({ page }) => {
  await saveWithLayers(page, "Blankable");
  await openList(page);
  await expect(page.locator(".exercise-row-material").first()).toContainText(/braço|fretboard/);

  await page.locator("#exercises a[id^=edit-]").first().click();
  await expect(page.locator("#fretboard-mode")).toBeVisible();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await pickMode(page, "blank");
  await saveExercise(page);

  await openList(page);
  await expect(page.locator(".exercise-row-material").first()).not.toContainText(/braço|fretboard/);
});

test("extras, highlights, strings off, note names and mirror survive Save and reload", async ({ page }) => {
  await openNewWithFretboard(page);
  await fillExercise(page, { name: "Full diagram" });
  await pickMode(page, "both");
  await page.locator("#degree-show-1").click();
  await page.locator("#degree-highlight-1").click();
  await page.locator("#fretboard-string-2").click();
  await page.locator("#fretboard-string-5").click();
  await page.locator("#fretboard-label-note").click();
  await page.locator("#fretboard-mirror").click();
  const before = await storedFretboard(page);
  await saveExercise(page);

  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#fretboard-mode")).toBeVisible();
  const after = (await storedFretboard(page)) as Record<string, unknown>;
  expect(after).toMatchObject({
    extras: [1],
    highlights: [0, 1],
    strings: [true, false, true, true, false, true],
    label: "note",
    mirrored: true,
  });
  expect(after).toMatchObject(before as Record<string, unknown>);
  await expect(page.locator("#fretboard-mirror")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#fretboard-label-note")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#fretboard-string-2")).toHaveAttribute("aria-pressed", "false");
});

// 023 US4: the region is saved, restored on reopen and counted by the leave guard.

async function reopen(page: import("@playwright/test").Page) {
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#fretboard-mode")).toBeVisible();
}

test("a fret range is restored after save and reload", async ({ page }) => {
  await openNewWithFretboard(page);
  await fillExercise(page, { name: "Range" });
  await pickMode(page, "scale");
  await pickRegion(page, "frets");
  await setFret(page, "from", "5");
  await setFret(page, "to", "8");
  await saveExercise(page);

  await reopen(page);
  await expect(page.locator("#fretboard-region-frets")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#fretboard-fret-from-input")).toHaveValue("5");
  await expect(page.locator("#fretboard-fret-to-input")).toHaveValue("8");
  expect(await storedFretboard(page)).toMatchObject({ region: { kind: "frets", from: 5, to: 8 } });
});

test("a CAGED shape is restored after save and reload", async ({ page }) => {
  await openNewWithFretboard(page);
  await fillExercise(page, { name: "Shape" });
  await pickMode(page, "scale");
  await pickRegion(page, "caged");
  const before = (await storedFretboard(page)) as { region: Record<string, unknown> };
  await saveExercise(page);

  await reopen(page);
  await expect(page.locator("#fretboard-region-caged")).toHaveAttribute("aria-pressed", "true");
  expect(await storedFretboard(page)).toMatchObject({ region: before.region });
});

test("a three-notes-per-string position is restored after save and reload", async ({ page }) => {
  await openNewWithFretboard(page);
  await fillExercise(page, { name: "Position" });
  await pickMode(page, "scale");
  await pickRegion(page, "nps");
  await page.locator("#fretboard-position-inc").click();
  const before = (await storedFretboard(page)) as { region: Record<string, unknown> };
  expect(before.region).toMatchObject({ kind: "nps", position: 2 });
  await saveExercise(page);

  await reopen(page);
  await expect(page.locator("#fretboard-region-nps")).toHaveAttribute("aria-pressed", "true");
  expect(await storedFretboard(page)).toMatchObject({ region: before.region });
});

test("a region change after reopening shows the leave guard; reverting clears it", async ({ page }) => {
  await openNewWithFretboard(page);
  await fillExercise(page, { name: "Region guard" });
  await pickMode(page, "scale");
  await pickRegion(page, "frets");
  await setFret(page, "from", "5");
  await setFret(page, "to", "8");
  await saveExercise(page);
  await reopen(page);

  await setFret(page, "to", "9");
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
  await page.locator("#unsaved-stay").click();

  await setFret(page, "to", "8");
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
});

test("a manual drawing is saved and reopened with marks and name; unsaved marks trigger the guard", async ({ page }) => {
  await openNewWithFretboard(page);
  await fillExercise(page, { name: "Manual lick" });
  await pickMode(page, "manual");
  await page.locator("#fretboard-mark-root").click();
  await page.locator("#fb-pos-6-5").click();
  await page.locator("#fretboard-mark-third").click();
  await page.locator("#fb-pos-5-4").click();
  await page.locator("#fretboard-name").fill("Box 1");
  await saveExercise(page);

  await page.reload();
  await expect(page.locator("#fretboard-mode")).toBeVisible();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#fretboard-mode-manual")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#fretboard-name")).toHaveValue("Box 1");
  await expect(page.locator("#fb-pos-6-5")).toHaveAttribute("data-mark", "root");
  await expect(page.locator("#fb-pos-5-4")).toHaveAttribute("data-mark", "third");

  await page.locator("#fb-pos-1-3").click();
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
  await page.locator("#unsaved-stay").click();
  await page.locator("#fb-pos-1-3").click();
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
});
