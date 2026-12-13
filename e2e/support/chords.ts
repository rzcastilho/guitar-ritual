import { expect, type Page } from "@playwright/test";
import { openNewExercise } from "./exercises";

export type StoredChord = {
  name: string;
  starting_fret: number;
  strings: { state: "muted" | "open" | "fretted"; row?: number; finger?: number | "T" }[];
  barre: { row: number; from: number } | null;
  root?: string;
  variation?: string;
};

/** Opens a new exercise and waits for the chord editor to be built. */
export async function openNewWithChords(page: Page) {
  await openNewExercise(page);
  await expect(page.locator("#chord-box")).toBeVisible();
}

/** The list the editor would submit (never the draft). */
export async function storedChords(page: Page): Promise<StoredChord[]> {
  return JSON.parse(await page.locator("#exercise_chords").inputValue()) as StoredChord[];
}

/**
 * Chooses the root and the variation, starts from the suggested shape at `index`, optionally
 * renames it, and adds it to the list.
 */
export async function addShape(page: Page, root: string, variation: string, index = 0, name?: string) {
  await page.locator("#chord-root").selectOption(root);
  await page.locator("#chord-variation").selectOption(variation);
  await page.locator(`#chord-shape-${index}`).click();
  if (name !== undefined) await page.locator("#chord-name").fill(name);
  await page.locator("#chord-add").click();
}

/** The chord names of the list cards, in order. */
export async function cardNames(page: Page): Promise<string[]> {
  return page.locator("#chord-cards .chord-card .chord-box__name").allTextContents();
}
