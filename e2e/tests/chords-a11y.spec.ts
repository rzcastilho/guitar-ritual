import { test, expect } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { addPreset, openNewWithChords, storedChords } from "../support/chords";

// SC-003: keyboard-only authoring, one image per box with the full sentence, 44-point targets.

const WCAG = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"];

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewWithChords(page);
});

test("the editor has no axe violations, with chords in the list and one being edited", async ({ page }) => {
  await addPreset(page, "F");
  await addPreset(page, "Bm");
  await page.locator("#chord-card-0-edit").click();
  const result = await new AxeBuilder({ page }).include("#exercise-chords").withTags(WCAG).analyze();
  expect(result.violations).toEqual([]);
});

test("keyboard only: presets, name, stepper, markers, cells, finger, barre and Add", async ({ page }) => {
  await page.locator("#chord-preset-C").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#chord-name")).toHaveValue("C");
  await page.locator("#chord-reset").focus();
  await page.keyboard.press("Enter");
  await page.locator("#chord-name").focus();
  await page.keyboard.type("Am");
  await page.keyboard.press("Tab");
  // At fret 1 the decrease button is disabled, so Tab skips it.
  await expect(page.locator("#chord-fret-up")).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page.locator("#chord-fret-value")).toHaveText("2");

  await page.locator("#chord-marker-6").focus();
  await page.keyboard.press("Space");
  await expect(page.locator("#chord-marker-6")).toHaveAttribute("aria-pressed", "false");

  await page.locator("#chord-cell-4-2").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#chord-cell-4-2")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#chord-cell-4-2")).toBeFocused();

  await page.locator("#chord-finger-2").focus();
  await page.keyboard.press("Space");
  await page.locator("#chord-barre").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#chord-barre-fret")).toBeVisible();
  await page.locator("#chord-add").focus();
  await page.keyboard.press("Enter");

  const [chord] = await storedChords(page);
  expect(chord).toMatchObject({ name: "Am", starting_fret: 2 });
  expect(chord.strings[2]).toEqual({ state: "fretted", row: 2, finger: 2 });
});

test("every box is one image with a sentence naming all six strings", async ({ page }) => {
  await addPreset(page, "Am");
  const box = page.locator("#chord-card-0 [role=img]");
  await expect(box).toHaveCount(1);
  const label = (await box.getAttribute("aria-label")) ?? "";
  expect(label.startsWith("Am: ")).toBe(true);
  expect(label.split(";").length).toBe(6);
  await expect(page.locator("#chord-card-0 svg")).toHaveAttribute("aria-hidden", "true");
});

for (const width of [320, 1440]) {
  test(`at ${width} every chord control is a 44-point target`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await addPreset(page, "F");
    const small = await page
      .locator("#chord-editor button")
      .evaluateAll((nodes) =>
        nodes
          .map((n) => ({ id: n.id, r: n.getBoundingClientRect() }))
          .filter(({ r }) => r.width > 0 && r.height > 0 && (r.width < 43.5 || r.height < 43.5))
          .map(({ id, r }) => `${id}: ${Math.round(r.width)}x${Math.round(r.height)}`),
      );
    expect(small).toEqual([]);
  });
}
