import { expect, type Locator, type Page } from "@playwright/test";
import { openNewExercise } from "./exercises";
import { seedPlan, type SeedGroup, type SeedVariation } from "./plans";

/** Opens a new exercise and waits for the tablature staff to be drawn. */
export async function openNewWithStaff(page: Page) {
  await openNewExercise(page);
  await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();
}

/** The staff cell of `string` (1 = highest) at staff `position` (1-based, across measures). */
export function cell(page: Page, string: number, position: number): Locator {
  return page.locator(`#tab-cell-${string}-${position}`);
}

/** Selects a cell by clicking it. */
export async function selectCell(page: Page, string: number, position: number) {
  await cell(page, string, position).click();
  await expect(cell(page, string, position)).toHaveAttribute("aria-pressed", "true");
}

/** The compact value the editor would submit: every tablature in order (`#exercise_tablatures`). */
export async function storedTablatures(page: Page) {
  return JSON.parse(await page.locator("#exercise_tablatures").inputValue()) as {
    label: string | null;
    signature: string;
    measures: number;
    tempo_hint: number | string | null;
    notes: unknown[];
  }[];
}

/** The first tablature of the value the editor would submit (the only one for a plain exercise). */
export async function storedTablature(page: Page) {
  return (await storedTablatures(page))[0];
}

/** The tab of variation `index` in the editor strip. */
export function editorTab(page: Page, index: number): Locator {
  return page.locator(`#tablature-tab-${index}`);
}

/** The texts of the editor tabs, in order. */
export function editorTabs(page: Page): Locator {
  return page.locator("#tablature-tabs [role=tab]");
}

/** Adds a tablature through the choice dialog. */
export async function addTablature(page: Page, kind: "blank" | "copy") {
  await page.locator("#tablature-add").click();
  await expect(page.locator("#tablature-add-dialog")).toBeVisible();
  await page.locator(`#tablature-add-${kind}`).click();
  await expect(page.locator("#tablature-add-dialog")).toBeHidden();
}

/** Interactive controls of the editor (not the staff cells) are at least 44 x 44 pt. */
export async function expectTablatureControlsLargeEnough(page: Page, min = 44) {
  const small = await page.evaluate((min) => {
    return Array.from(document.querySelectorAll("#tablature-editor button:not(.tab-cell)"))
      .map((e) => ({ e, r: e.getBoundingClientRect() }))
      .filter(({ r }) => r.width > 0 && r.height > 0)
      .filter(({ r }) => r.width < min - 0.5 || r.height < min - 0.5)
      .map(({ e, r }) => `${e.id} ${Math.round(r.width)}x${Math.round(r.height)}`);
  }, min);
  expect(small, "tablature controls under 44x44").toEqual([]);
}

/** Two labeled tablatures: "Position 5" without a hint and "Legato" with a 96 BPM hint. */
export const POSITION_5_AND_LEGATO: SeedVariation[] = [
  { label: "Position 5", notes: [[1, 5, 7, null]] },
  { label: "Legato", tempo_hint: 96, notes: [[2, 1, 3, "h"], [3, 3, 5, null]] },
];

/**
 * Seeds a plan whose groups carry an exercise with several labeled tablatures (test-support
 * endpoint, `tablatures` key). `group` adds or overrides seed fields (tools, tempos, ...).
 */
export async function seedVariations(
  page: Page,
  variations: SeedVariation[] = POSITION_5_AND_LEGATO,
  group: Partial<SeedGroup> = {},
): Promise<string> {
  return seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tablatures: variations, ...group }]);
}

/** The tab of variation `index` in the practice switcher. */
export function practiceTab(page: Page, index: number): Locator {
  return page.locator(`#practice-tablature-tab-${index}`);
}
