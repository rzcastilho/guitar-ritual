import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { marked, openNewWithFretboard, pickMode, position, storedFretboard } from "../support/fretboard";

// US1: build a scale or chord diagram in the editor (quickstart § 3 step 1, first half).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
});

test("a new exercise starts Blank: only the mode control is shown", async ({ page }) => {
  await openNewWithFretboard(page);

  await expect(page.locator("#fretboard-mode button")).toHaveCount(4);
  await expect(page.locator("#fretboard-mode-blank")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#fretboard-board")).toBeHidden();
  await expect(page.locator("#fretboard-status")).toBeHidden();
  expect(await storedFretboard(page)).toBe("blank");
});

test("Scale shows C major with the status line", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "scale");

  await expect(page.locator("#fretboard-board .fb-row[data-string]")).toHaveCount(6);
  await expect(page.locator("#fretboard-board .fb-row[data-string='1'] .fb-cell")).toHaveCount(18);
  await expect(page.locator("#fretboard-status")).toContainText(/C Major \(Ionian\) · \d+ notes|C Maior \(Jônio\) · \d+ notas/);
  await expect(position(page, 5, 3)).toHaveAttribute("data-family", "root");
  await expect(position(page, 5, 3)).toHaveText("1");
  await expect(position(page, 5, 1)).not.toHaveAttribute("data-kind");
});

test("A Minor pentatonic marks A C D E G", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "scale");

  await page.locator("#fretboard-root-9").click();
  await page.locator("#fretboard-scale").selectOption("minor_pentatonic");

  // string 5 is the A string: A (0), C (3), D (5), and no B (2)
  await expect(position(page, 5, 0)).toHaveAttribute("data-kind", "scale");
  await expect(position(page, 5, 3)).toHaveAttribute("data-kind", "scale");
  await expect(position(page, 5, 5)).toHaveAttribute("data-kind", "scale");
  await expect(position(page, 5, 2)).not.toHaveAttribute("data-kind");
  await expect(position(page, 5, 0)).toHaveText("1");
  await expect(position(page, 5, 3)).toHaveText("♭3");
  const stored = await storedFretboard(page);
  expect(stored).toMatchObject({ mode: "scale", root: 9, scale: "minor_pentatonic" });
});

test("Chord marks only the chord tones", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "chord");

  await expect(page.locator("#fretboard-chord-field")).toBeVisible();
  await expect(page.locator("#fretboard-scale-field")).toBeHidden();
  await page.locator("#fretboard-chord").selectOption("min7");
  // C minor 7th on string 5 (A): C at 3, E♭ at 6, G at 10, B♭ at 13
  await expect(position(page, 5, 3)).toHaveAttribute("data-kind", "chord");
  await expect(position(page, 5, 6)).toHaveAttribute("data-kind", "chord");
  await expect(position(page, 5, 5)).not.toHaveAttribute("data-kind");
  await expect(page.locator("#fretboard-status")).toContainText(/C (Minor 7th|Menor com 7ª)/);
});

test("Scale + chord marks scale-only notes with data-kind scale", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "both");

  await expect(page.locator("#fretboard-chord-root-field")).toBeVisible();
  await expect(marked(page).first()).toBeVisible();
  const kinds = await marked(page).evaluateAll((nodes) => [...new Set(nodes.map((n) => (n as HTMLElement).dataset.kind))].sort());
  expect(kinds).toEqual(["chord", "scale"]);
});

test("a click repaints the board in under 200 ms", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "scale");

  const elapsed = await page.evaluate(async () => {
    const start = performance.now();
    (document.querySelector("#fretboard-root-9") as HTMLElement).click();
    await new Promise((resolve) => requestAnimationFrame(() => resolve(null)));
    const open = document.querySelector("#fb-pos-5-0") as HTMLElement;
    return { ms: performance.now() - start, root: open.dataset.family };
  });
  expect(elapsed.root).toBe("root");
  expect(elapsed.ms).toBeLessThan(200);
});

// US2: show and highlight degrees (quickstart § 3 step 1).

test("#quick-thirds on A minor pentatonic gives every C the third color and ♭3", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "scale");
  await page.locator("#fretboard-root-9").click();
  await page.locator("#fretboard-scale").selectOption("minor_pentatonic");

  await page.locator("#quick-thirds").click();

  // C is fret 1 on string 2, 5 on string 3, 10 on string 4, 3 on string 5, 8 on string 6, 8 on string 1
  for (const [string, fret] of [[2, 1], [3, 5], [4, 10], [5, 3], [6, 8], [1, 8]]) {
    const cell = position(page, string, fret);
    await expect(cell).toHaveAttribute("data-family", "third");
    await expect(cell).toHaveAttribute("data-highlighted", "true");
    await expect(cell).toHaveText("♭3");
  }
  expect(await storedFretboard(page)).toMatchObject({ highlights: [0, 3] });
});

test("the grid adds an extra degree and highlights it", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "scale");
  await page.locator("#fretboard-root-9").click();
  await page.locator("#fretboard-scale").selectOption("minor_pentatonic");

  await page.locator("#degree-show-2").click();
  await expect(position(page, 5, 2)).toHaveAttribute("data-kind", "extra");
  await page.locator("#degree-highlight-2").click();
  await expect(position(page, 5, 2)).toHaveAttribute("data-highlighted", "true");
  await expect(page.locator("#degree-highlight-0")).toBeDisabled();
  await expect(page.locator("#degree-highlight-1")).toBeDisabled();
});

test("diminished offers add-seventh (♭7) and dim7 does not", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "chord");
  await page.locator("#fretboard-chord").selectOption("diminished");

  await page.locator("#quick-add-seventh").click();
  expect(await storedFretboard(page)).toMatchObject({ extras: [10], highlights: [0, 10] });
  await expect(page.locator("#quick-add-seventh")).toHaveCount(0);

  await page.locator("#fretboard-chord").selectOption("dim7");
  await expect(page.locator("#quick-add-seventh")).toHaveCount(0);
});

// US3: strings, note text, mirror, legend, status and tuning (quickstart § 3 steps 2 and 4).

test("strings off one by one end in 'no notes marked' with the board still drawn", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "scale");
  const before = await marked(page).count();

  await page.locator("#fretboard-string-1").click();
  await expect(page.locator("#fretboard-string-1")).toHaveAttribute("aria-pressed", "false");
  await expect(page.locator("#fretboard-board .fb-row[data-string='1']")).toHaveAttribute("data-off", "true");
  expect(await marked(page).count()).toBeLessThan(before);

  for (const s of [2, 3, 4, 5, 6]) await page.locator(`#fretboard-string-${s}`).click();
  await expect(page.locator("#fretboard-status")).toContainText(/no notes marked|nenhuma nota marcada/i);
  await expect(page.locator("#fretboard-board .fb-row[data-string]")).toHaveCount(6);
  await expect(page.locator("#fretboard-status")).toHaveAttribute("aria-live", "polite");
});

test("Note name uses sharps and Mirror puts fret 0 rightmost", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "scale");
  await page.locator("#fretboard-root-1").click();
  await page.locator("#fretboard-label-note").click();
  await expect(position(page, 5, 4)).toHaveText("C♯");
  await expect(page.locator("#fretboard-board")).not.toContainText("♭");
  await expect(page.locator("#fretboard-legend")).toBeVisible();

  const frets = page.locator("#fretboard-board .fb-row[data-string='1'] .fb-cell");
  await expect(frets.first()).toHaveAttribute("data-fret", "0");
  await page.locator("#fretboard-mirror").click();
  await expect(page.locator("#fretboard-mirror")).toHaveAttribute("aria-pressed", "true");
  await expect(frets.last()).toHaveAttribute("data-fret", "0");
  await expect(position(page, 5, 4)).toHaveText("C♯");
});

test("a tuning change warns about the fretboard; Cancel keeps Standard, Continue recomputes", async ({ page }) => {
  await openNewWithFretboard(page);
  await pickMode(page, "scale");
  await page.locator("#fretboard-label-note").click();
  await expect(position(page, 6, 0)).toHaveText("E");

  await page.locator("#tablature-tuning-drop_d").click();
  await expect(page.locator("#tablature-tuning-dialog")).toBeVisible();
  await expect(page.locator("#tablature-tuning-dialog-body")).toContainText(/fretboard|braço/i);
  await page.locator("#tablature-tuning-cancel").click();
  await expect(page.locator("#tablature-tuning-standard")).toHaveAttribute("aria-pressed", "true");
  await expect(position(page, 6, 0)).toHaveText("E");

  await page.locator("#tablature-tuning-drop_d").click();
  await page.locator("#tablature-tuning-continue").click();
  await expect(position(page, 6, 0)).toHaveText("D");
});
