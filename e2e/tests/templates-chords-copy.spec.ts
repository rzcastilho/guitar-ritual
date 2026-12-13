import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { cardNames, storedChords, type StoredChord } from "../support/chords";
import { mintTeamToken } from "../support/templates";
import { deleteAllPlans, plan, pushPlans } from "../support/gallery";
import { customizeTemplate, loadTemplates, openLibrary, openTemplateView, template } from "../support/templates";

// 041 US4: chords travel with the exercise: template view, customize copy, data export.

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

test("a template shows its chords read-only and customizing copies them in order", async ({ page, request }) => {
  const name = `Chorded ${Date.now()}`;
  await loadTemplates(request, [template(`chorded-${Date.now()}`, name, { chords: [AM, C] })]);
  await signInFresh(page);
  await openLibrary(page);
  await openTemplateView(page, name);

  const boxes = page.locator("#template-chords .chord-box");
  await expect(boxes).toHaveCount(2);
  await expect(page.locator("#template-chords .chord-box__name")).toHaveText(["Am", "C"]);
  await expect(page.locator("#template-chords button")).toHaveCount(0);

  await openLibrary(page);
  await customizeTemplate(page, name);
  expect(await cardNames(page)).toEqual(["Am", "C"]);
  expect((await storedChords(page)).map((chord) => chord.name)).toEqual(["Am", "C"]);
});

test("the data export carries the chords of an own exercise", async ({ page, request }) => {
  const name = `Exported ${Date.now()}`;
  await loadTemplates(request, [template(`exported-${Date.now()}`, name, { chords: [AM] })]);
  await signInFresh(page);
  await openLibrary(page);
  await customizeTemplate(page, name);
  await page.locator("#save-exercise").click();
  await expect(page).toHaveURL(/\/exercises(\/[0-9a-f-]+)?(\?.*)?$/);

  await page.goto("/account/export");
  const [download] = await Promise.all([page.waitForEvent("download"), page.locator("#data-export-submit").click()]);
  const text = await (await import("node:fs/promises")).readFile((await download.path())!, "utf8");
  const doc = JSON.parse(text) as { format_version: number; exercises: { chords: StoredChord[] }[] };

  expect(doc.format_version).toBe(1);
  expect(doc.exercises.some((exercise) => exercise.chords.map((chord) => chord.name).join() === "Am")).toBe(true);
  expect(doc.exercises.every((exercise) => Array.isArray(exercise.chords))).toBe(true);
});

// 042 US5: root, variation, the thumb finger and the label mode survive a gallery copy.
test.describe("gallery copy keeps root, variation, T and mode", () => {
  test.describe.configure({ mode: "serial" });

  test("a team plan copied from the gallery carries the chord and its label mode", async ({ page, request }) => {
    const stamp = Date.now();
    const am7: StoredChord = {
      ...AM,
      name: "Am7",
      root: "A",
      variation: "m7",
      strings: AM.strings.map((string, index) => (index === 2 ? { ...string, finger: "T" as const } : string)),
    };
    const key = `chord-copy-${stamp}`;
    const name = `Chord copy ${stamp}`;
    const token = await mintTeamToken(request);
    await deleteAllPlans(request);
    await pushPlans(
      request,
      token,
      [plan(`plan-${key}`, `Plan ${key}`, { blocks: [{ template: key, day: 1, position: 1, duration_minutes: 10 }] })],
      [template(key, name, { chords: [am7], chord_label_mode: "intervals" })],
    );

    await signInFresh(page);
    await page.goto(`/gallery/plans/plan-${key}`);
    await page.locator("#gallery-copy").click();
    await page.locator("#gallery-copy-not-now").click();
    await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);

    await openLibrary(page);
    await page.locator("#exercise-search").fill(name);
    await page.locator("#exercises li[data-origin=own]", { hasText: name }).locator("a").first().click();
    await expect(page.locator("#chord-box")).toBeVisible();

    await expect(page.locator("#chord-labels-intervals")).toHaveAttribute("aria-pressed", "true");
    const [chord] = await storedChords(page);
    expect(chord.root).toBe("A");
    expect(chord.variation).toBe("m7");
    expect(chord.strings.some((string) => string.finger === "T")).toBe(true);
  });
});
