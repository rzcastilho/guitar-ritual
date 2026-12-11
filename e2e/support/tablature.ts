import { expect, type Locator, type Page } from "@playwright/test";
import { openNewExercise } from "./exercises";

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

/** The compact value the editor would submit. */
export async function storedTablature(page: Page) {
  return JSON.parse(await page.locator("#exercise_tablature").inputValue()) as {
    signature: string;
    measures: number;
    notes: unknown[];
  };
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
