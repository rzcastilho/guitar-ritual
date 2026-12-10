import { expect, type Locator, type Page } from "@playwright/test";
import { openNewExercise } from "./exercises";

/** Opens a new exercise and waits for the fretboard editor to be built. */
export async function openNewWithFretboard(page: Page) {
  await openNewExercise(page);
  await expect(page.locator("#fretboard-mode")).toBeVisible();
}

/** The fretboard position of `string` (1 = highest) at `fret` (0-17). */
export function position(page: Page, string: number, fret: number): Locator {
  return page.locator(`#fb-pos-${string}-${fret}`);
}

/** Every marked position of the board. */
export function marked(page: Page): Locator {
  return page.locator("#fretboard-board [data-kind]");
}

/** Picks a fretboard mode (blank, scale, chord, both). */
export async function pickMode(page: Page, mode: "blank" | "scale" | "chord" | "both") {
  await page.locator(`#fretboard-mode [data-value="${mode}"]`).click();
  await expect(page.locator(`#fretboard-mode [data-value="${mode}"]`)).toHaveAttribute("aria-pressed", "true");
}

/** The value the editor would submit: "blank" or the stored configuration. */
export async function storedFretboard(page: Page) {
  const value = await page.locator("#exercise_fretboard").inputValue();
  return value === "blank" ? "blank" : (JSON.parse(value) as Record<string, unknown>);
}

/** Picks a region kind (whole, frets, caged, nps). */
export async function pickRegion(page: Page, kind: "whole" | "frets" | "caged" | "nps") {
  await page.locator(`#fretboard-region-${kind}`).click();
  await expect(page.locator(`#fretboard-region-${kind}`)).toHaveAttribute("aria-pressed", "true");
}

/** Types a fret bound and applies it with Enter. */
export async function setFret(page: Page, which: "from" | "to", value: string) {
  const input = page.locator(`#fretboard-fret-${which}-input`);
  await input.fill(value);
  await input.press("Enter");
}

/** The region hint text ("Frets 5–8" or the whole-neck sentence). */
export function regionHint(page: Page): Locator {
  return page.locator("#fretboard-region-hint");
}

/** The status line of the editor. */
export function regionStatus(page: Page): Locator {
  return page.locator("#fretboard-status");
}
