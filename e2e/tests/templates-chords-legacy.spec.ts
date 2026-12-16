import { test, expect } from "@playwright/test";
import { saveExercise, signInFresh } from "../support/exercises";
import { cardNames } from "../support/chords";
import { customizeTemplate, loadTemplates, openLibrary, template } from "../support/templates";

// Loads a template, which every user sees, so it belongs to the `templates` project: the `chromium`
// specs run in parallel and expect an empty library.

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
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
