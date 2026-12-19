import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import type { SeedVariation } from "../support/plans";
import { signIn } from "../support/auth";
import { openGallery, publishPlan, withdrawPublication } from "../support/gallery";
import { createExercise, fillExercise, openNewExercise, saveExercise, signInFresh as signInEditor } from "../support/exercises";
import { expectNoPageHScroll } from "../support/layout";
import {
  POSITION_5_AND_LEGATO,
  addTablature,
  cell,
  editorTab,
  editorTabs,
  expectTablatureControlsLargeEnough,
  practiceTab,
  seedVariations,
  selectCell,
  storedTablatures,
} from "../support/tablature";

// US1 (049): an exercise keeps its labeled tablatures together; the practice block shows a
// switcher, applies the variation's tempo hint and remembers the choice for the session.
// US2 (049): the editor manages them from a tab strip above the staff.
// US5 (049): the strip and the switchers work by keyboard alone and are announced in both languages.

test.use({ timezoneId: "America/Sao_Paulo" });

const METRONOME = { tools: ["metronome"], start_bpm: 100, target_bpm: 120 };

test.describe("practice switcher", () => {
  test.beforeEach(async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
  });

  test("one tablature shows no switcher, even a labeled one", async ({ page }) => {
    await seedVariations(page, [{ label: "Position 5", notes: [[1, 5, 7, null]] }]);
    await openPractice(page);

    await expect(page.locator("#practice-tablature")).toBeVisible();
    await expect(page.locator("#practice-tablature-switcher")).toHaveCount(0);
    await expect(page.locator("#practice-tablature-announce")).toHaveCount(0);
    await expect(page.locator("#practice-tablature-host")).not.toContainText("Position 5");
  });

  test("two tablatures show the switcher with the first selected and its staff", async ({ page }) => {
    await seedVariations(page);
    await openPractice(page);

    const tablist = page.locator("#practice-tablature-switcher");
    await expect(tablist).toHaveAttribute("role", "tablist");
    await expect(tablist.getByRole("tab")).toHaveText(["Position 5", "Legato"]);
    await expect(practiceTab(page, 0)).toHaveAttribute("aria-selected", "true");
    await expect(practiceTab(page, 1)).toHaveAttribute("aria-selected", "false");
    await expect(page.locator("#practice-tablature .tab-row[data-string='1'] .tab-cell[data-position='5']")).toHaveText("7");

    await practiceTab(page, 1).click();
    await expect(practiceTab(page, 1)).toHaveAttribute("aria-selected", "true");
    await expect(page.locator("#practice-tablature .tab-row[data-string='2'] .tab-cell[data-position='1']")).toHaveText("3h");
    await expect(page.locator("#practice-tablature .tab-row[data-string='1'] .tab-cell[data-position='5']")).not.toHaveText("7");
    await expect(page.locator("#practice-tablature-announce")).toHaveText("Legato, 2 de 2");
  });

  test("the hint sets the metronome tempo, and a variation without hint falls back", async ({ page }) => {
    await seedVariations(page, POSITION_5_AND_LEGATO, METRONOME);
    await openPractice(page);

    await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "100");
    await practiceTab(page, 1).click();
    await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "96");
    await expect(page.locator("#metronome-origin")).toHaveText("Tempo da variação");
    await practiceTab(page, 0).click();
    await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "100");
    await expect(page.locator("#metronome-origin")).toHaveText("Andamento inicial do bloco");
  });

  test("a hint is ignored in a block without the metronome", async ({ page }) => {
    await seedVariations(page);
    await openPractice(page);

    await practiceTab(page, 1).click();
    await expect(page.locator("#metronome")).toHaveCount(0);
    await expect(practiceTab(page, 1)).toHaveAttribute("aria-selected", "true");
  });

  test("the choice is remembered per block across blocks and a reload, and a new session opens on the first", async ({ page, context }) => {
    await seedPlan(page, [
      { day: 2, count: 1, duration_minutes: 5, tablatures: POSITION_5_AND_LEGATO, ...METRONOME },
      { day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 60, target_bpm: 80 },
    ]);
    await openPractice(page);

    await practiceTab(page, 1).click();
    await page.locator("#practice-blocks > li").nth(1).locator("button").first().click();
    await expect(page.locator("#practice-tablature-switcher")).toHaveCount(0);
    await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "60");

    await page.locator("#practice-blocks > li").nth(0).locator("button").first().click();
    await expect(practiceTab(page, 1)).toHaveAttribute("aria-selected", "true");
    await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "96");

    await page.reload();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
    await expect(practiceTab(page, 1)).toHaveAttribute("aria-selected", "true");

    // A new tab has a new browser session: nothing is remembered.
    const fresh = await context.newPage();
    await fresh.clock.install({ time: TUESDAY_NOON });
    await openPractice(fresh);
    await expect(practiceTab(fresh, 0)).toHaveAttribute("aria-selected", "true");
  });

  test("switching works offline", async ({ page, context }) => {
    await seedVariations(page, POSITION_5_AND_LEGATO, METRONOME);
    await openPractice(page);

    await context.setOffline(true);
    await practiceTab(page, 1).click();
    await expect(practiceTab(page, 1)).toHaveAttribute("aria-selected", "true");
    await expect(page.locator("#practice-tablature .tab-row[data-string='2'] .tab-cell[data-position='1']")).toHaveText("3h");
    await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "96");
    await context.setOffline(false);
  });

  test("the arrow keys move between tabs and Enter selects", async ({ page }) => {
    await seedVariations(page);
    await openPractice(page);

    await practiceTab(page, 0).focus();
    await page.keyboard.press("ArrowRight");
    await expect(practiceTab(page, 1)).toBeFocused();
    await page.keyboard.press("Enter");
    await expect(practiceTab(page, 1)).toHaveAttribute("aria-selected", "true");
    await page.keyboard.press("ArrowRight");
    await expect(practiceTab(page, 0)).toBeFocused();
  });
});

test.describe("editor tab strip", () => {
  test.beforeEach(async ({ page }) => {
    await signInEditor(page);
  });

  /** Opens a new exercise with the staff drawn, named so that Save is accepted. */
  async function openEditor(page: Page, name = "Variations") {
    await openNewExercise(page);
    await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();
    await fillExercise(page, { name });
  }

  async function writeNote(page: Page, string: number, position: number, fret: string) {
    await selectCell(page, string, position);
    await page.keyboard.type(fret);
    await expect(cell(page, string, position)).toHaveText(fret);
  }

  const label = (page: Page) => page.locator("#tablature-label");

  test("one unlabeled tablature shows the placeholder tab, then Add → Copy of current names both", async ({ page }) => {
    await openEditor(page);
    await expect(editorTabs(page)).toHaveText(["Tablatura"]);
    await expect(page.locator("#tablature-remove")).toBeDisabled();

    await writeNote(page, 3, 1, "12");
    await addTablature(page, "copy");

    await expect(editorTabs(page)).toHaveText(["Variação 1", "Variação 2"]);
    await expect(editorTab(page, 1)).toHaveAttribute("aria-selected", "true");
    await expect(cell(page, 3, 1)).toHaveText("12");

    // The copy is independent from the original.
    await writeNote(page, 2, 2, "7");
    await editorTab(page, 0).click();
    await expect(cell(page, 2, 2)).toHaveText("");
    await expect(cell(page, 3, 1)).toHaveText("12");
  });

  test("rename a tablature and set its tempo; Add → Blank gives an empty staff", async ({ page }) => {
    await openEditor(page);
    await writeNote(page, 1, 1, "5");
    await label(page).fill("Position 5");
    await page.locator("#tablature-tempo-hint").fill("90");
    await expect(editorTabs(page)).toHaveText(["Position 5"]);

    await addTablature(page, "blank");
    await expect(editorTabs(page)).toHaveText(["Position 5", "Variação 1"]);
    await expect(cell(page, 1, 1)).toHaveText("");
    await expect(page.locator("#tablature-tempo-hint")).toHaveValue("");
    await expect(label(page)).toHaveValue("Variação 1");

    const stored = await storedTablatures(page);
    expect(stored.map((t) => t.label)).toEqual(["Position 5", "Variação 1"]);
    expect(stored.map((t) => t.tempo_hint)).toEqual([90, null]);
  });

  test("the choice dialog cancels with Escape and returns focus to Add", async ({ page }) => {
    await openEditor(page);
    await page.locator("#tablature-add").click();
    await expect(page.locator("#tablature-add-blank")).toBeFocused();
    await page.keyboard.press("Escape");
    await expect(page.locator("#tablature-add-dialog")).toBeHidden();
    await expect(page.locator("#tablature-add")).toBeFocused();
    await expect(editorTabs(page)).toHaveCount(1);
  });

  test("inline errors for a long label, a missing label, a duplicate and a bad tempo", async ({ page }) => {
    await openEditor(page);
    await addTablature(page, "blank");

    await label(page).fill("a".repeat(41));
    await expect(page.locator("#tablature-label-error")).toBeVisible();
    await label(page).fill("");
    await expect(page.locator("#tablature-label-error")).toBeVisible();
    await label(page).fill(" variação 1 ");
    await expect(page.locator("#tablature-label-error")).toBeVisible();
    await label(page).fill("Legato");
    await expect(page.locator("#tablature-label-error")).toBeHidden();

    await page.locator("#tablature-tempo-hint").fill("1.5");
    await expect(page.locator("#tablature-tempo-hint-error")).toBeVisible();
    await page.locator("#tablature-tempo-hint").fill("241");
    await expect(page.locator("#tablature-tempo-hint-error")).toBeVisible();
    await page.locator("#tablature-tempo-hint").fill("240");
    await expect(page.locator("#tablature-tempo-hint-error")).toBeHidden();
  });

  test("reorder with the move buttons and by dragging a tab; labels stay with their tablatures", async ({ page }) => {
    await openEditor(page);
    await label(page).fill("A");
    await addTablature(page, "blank");
    await label(page).fill("B");
    await addTablature(page, "blank");
    await label(page).fill("C");
    await expect(editorTabs(page)).toHaveText(["A", "B", "C"]);

    await page.locator("#tablature-move-earlier").click();
    await expect(editorTabs(page)).toHaveText(["A", "C", "B"]);
    await expect(editorTab(page, 1)).toHaveAttribute("aria-selected", "true");
    await expect(page.locator("#tablature-move-earlier")).toBeFocused();
    await expect(page.locator("#tablature-variations-announce")).toHaveText("C, 2 de 3");

    await page.locator("#tablature-move-earlier").click();
    await expect(editorTabs(page)).toHaveText(["C", "A", "B"]);
    await expect(page.locator("#tablature-move-earlier")).toBeDisabled();

    await editorTab(page, 2).dragTo(editorTab(page, 0));
    await expect(editorTabs(page)).toHaveText(["B", "C", "A"]);
    expect((await storedTablatures(page)).map((t) => t.label)).toEqual(["B", "C", "A"]);
  });

  test("remove: a blank tablature goes at once, one with notes asks first", async ({ page }) => {
    await openEditor(page);
    await writeNote(page, 3, 1, "5");
    await label(page).fill("Written");
    await addTablature(page, "blank");
    await label(page).fill("Empty");

    await page.locator("#tablature-remove").click();
    await expect(page.locator("#tablature-remove-dialog")).toBeHidden();
    await expect(editorTabs(page)).toHaveText(["Written"]);
    await expect(page.locator("#tablature-remove")).toBeDisabled();

    await addTablature(page, "copy");
    await expect(editorTabs(page)).toHaveCount(2);
    await page.locator("#tablature-remove").click();
    await expect(page.locator("#tablature-remove-dialog")).toBeVisible();
    await page.locator("#tablature-remove-cancel").click();
    await expect(editorTabs(page)).toHaveCount(2);

    await page.locator("#tablature-remove").click();
    await page.locator("#tablature-remove-continue").click();
    await expect(editorTabs(page)).toHaveCount(1);
    await expect(cell(page, 3, 1)).toHaveText("5");
  });

  test("the strip stops at 8 tablatures with the limit text", async ({ page }) => {
    await openEditor(page);
    for (let i = 0; i < 7; i++) await addTablature(page, "blank");
    await expect(editorTabs(page)).toHaveCount(8);
    await expect(page.locator("#tablature-add")).toBeDisabled();
    await expect(page.locator("#tablature-variation-limit")).toBeVisible();
    await expect(page.locator("#tablature-duplicate")).toBeDisabled();
  });

  test("switching keeps the edits of every tablature", async ({ page }) => {
    await openEditor(page);
    await writeNote(page, 3, 1, "5");
    await addTablature(page, "blank");
    await writeNote(page, 2, 2, "7");
    await editorTab(page, 0).click();
    await expect(cell(page, 3, 1)).toHaveText("5");
    await expect(cell(page, 2, 2)).toHaveText("");
    await editorTab(page, 1).click();
    await expect(cell(page, 2, 2)).toHaveText("7");
    await expect(page.locator("#tablature-variations-announce")).toHaveText("Variação 2, 2 de 2");
  });

  test("keyboard: arrows move between tabs and Enter selects", async ({ page }) => {
    await openEditor(page);
    await addTablature(page, "blank");
    await editorTab(page, 1).focus();
    await page.keyboard.press("ArrowLeft");
    await expect(editorTab(page, 0)).toBeFocused();
    await page.keyboard.press("Enter");
    await expect(editorTab(page, 0)).toHaveAttribute("aria-selected", "true");
  });

  test("save, reload: order, labels, tempo hints and notes are as left", async ({ page }) => {
    await openEditor(page, "Saved variations");
    await writeNote(page, 3, 1, "5");
    await label(page).fill("Position 5");
    await addTablature(page, "blank");
    await label(page).fill("Legato");
    await page.locator("#tablature-tempo-hint").fill("96");
    await writeNote(page, 2, 3, "7");
    await page.locator("#tablature-move-earlier").click();
    await expect(editorTabs(page)).toHaveText(["Legato", "Position 5"]);
    await saveExercise(page);

    await page.reload();
    await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();
    await expect(editorTabs(page)).toHaveText(["Legato", "Position 5"]);
    await expect(editorTab(page, 0)).toHaveAttribute("aria-selected", "true");
    await expect(label(page)).toHaveValue("Legato");
    await expect(page.locator("#tablature-tempo-hint")).toHaveValue("96");
    await expect(cell(page, 2, 3)).toHaveText("7");
    await editorTab(page, 1).click();
    await expect(cell(page, 3, 1)).toHaveText("5");
    await expect(page.locator("#tablature-tempo-hint")).toHaveValue("");
  });

  test("an invalid tablature refuses the whole save and names it", async ({ page }) => {
    await createExercise(page, { name: "Stored name" });
    await page.reload();
    await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();

    await fillExercise(page, { name: "Changed name" });
    await addTablature(page, "blank");
    await label(page).fill("Variação 1");
    await expect(page.locator("#tablature-label-error")).toBeVisible();
    await page.locator("#save-exercise").click();

    await expect(page.locator("#tablature-error")).toBeVisible();
    await expect(page.locator("#tablature-error")).toContainText("Variação 1");
    await page.reload();
    await expect(page.locator("#exercise_name")).toHaveValue("Stored name");
    await expect(editorTabs(page)).toHaveCount(1);
  });

  test("a changed label, order or tablature count asks before leaving; a saved one does not", async ({ page }) => {
    await createExercise(page, { name: "Leave" });
    await page.reload();
    await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();
    await expect(page.locator(".phx-connected")).toBeVisible();

    await label(page).fill("Renamed");
    await page.locator("#back-to-list").click();
    await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
    await page.locator("#unsaved-stay").click();

    await saveExercise(page);
    await addTablature(page, "blank");
    await page.locator("#back-to-list").click();
    await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
    await page.locator("#unsaved-discard").click();
    await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  });

  test("the tuning warning also counts the notes of another tablature", async ({ page }) => {
    await openEditor(page);
    await writeNote(page, 3, 1, "5");
    await addTablature(page, "blank");
    await page.locator("#tablature-tuning-drop_d").click();
    await expect(page.locator("#tablature-tuning-dialog")).toBeVisible();
    await page.locator("#tablature-tuning-cancel").click();
    await expect(page.locator("#tablature-tuning-standard")).toHaveAttribute("aria-pressed", "true");
  });
});

// US4 (049): variations travel with a publication: the gallery detail shows the read-only
// switcher, and a copy into another account keeps every tablature, independent of the original.
test.describe("gallery", () => {
  const persona = (label: string, name: string) => {
    const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
    return { sub: `variations-${label}-${id}`, email: `variations-${label}-${id}@example.com`, name };
  };

  const THREE: SeedVariation[] = [
    { label: "Position 5", tempo_hint: 90, notes: [[1, 5, 7, null]] },
    { label: "Legato", notes: [[2, 1, 3, "h"]] },
    { label: "Alternate", tempo_hint: 120, notes: [[3, 3, 5, null]] },
  ];

  test("a published exercise with three tablatures shows the switcher, a single one shows none, and a copy keeps all three", async ({ browser, page }) => {
    const title = `Variations week ${Date.now()}`;
    const authorContext = await browser.newContext({ locale: "pt-BR", timezoneId: "America/Sao_Paulo" });
    const author = await authorContext.newPage();
    let planId = "";

    try {
      await signIn(author, persona("author", "Ana Souza"));
      planId = await seedPlan(author, [
        { day: 2, count: 1, duration_minutes: 10, tablatures: THREE },
        { day: 3, count: 1, duration_minutes: 10, tablature: { signature: "4/4", measures: 1, notes: [[1, 1, 5, null]] } },
      ]);
      await publishPlan(author, planId, { title });

      await signIn(page, persona("reader", "Bruno Lima"));
      await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
      await page.locator("#gallery_plans > li a").click();
      await expect(page.locator("#gallery-plan-title")).toHaveText(title);

      const row = (name: string) => page.locator("#gallery-exercises li").filter({ hasText: name });

      // Three tablatures: the read-only switcher opens on the first.
      await row("Seeded exercise 2").locator("a").first().click();
      await expect(page.locator("#gallery-exercise-name")).toHaveText("Seeded exercise 2");
      await expect(page.locator("#template-tablature-switcher").getByRole("tab")).toHaveText(["Position 5", "Legato", "Alternate"]);
      await expect(page.locator("#template-tablature-tab-0")).toHaveAttribute("aria-selected", "true");
      await expect(page.locator("#template-tablature .tab-row[data-string='1'] .tab-cell[data-position='5']")).toHaveText("7");
      await page.locator("#template-tablature-tab-1").click();
      await expect(page.locator("#template-tablature .tab-row[data-string='2'] .tab-cell[data-position='1']")).toHaveText("3h");

      // One tablature: the staff alone.
      await page.locator("#gallery-exercise-back").click();
      await row("Seeded exercise 3").locator("a").first().click();
      await expect(page.locator("#gallery-exercise-name")).toHaveText("Seeded exercise 3");
      await expect(page.locator("#template-tablature figure")).toBeVisible();
      await expect(page.locator("#template-tablature-switcher")).toHaveCount(0);
      await page.locator("#gallery-exercise-back").click();

      // The copy keeps all three, with labels, order, hints and notes.
      await page.locator("#gallery-copy").click();
      await page.locator("#gallery-copy-not-now").click();
      await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);

      await page.goto("/exercises");
      await expect(page.locator("#exercises-heading")).toBeVisible();
      await page.locator(".exercise-row").filter({ hasText: "Seeded exercise 2" }).locator("a[id^='edit-']").first().click();
      await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();
      await expect(editorTabs(page)).toHaveText(["Position 5", "Legato", "Alternate"]);
      expect((await storedTablatures(page)).map((v) => [v.label, v.tempo_hint, v.notes.length])).toEqual([
        ["Position 5", 90, 1],
        ["Legato", null, 1],
        ["Alternate", 120, 1],
      ]);

      // Editing the copy leaves the author's exercise as published.
      await page.locator("#tablature-label").fill("Mine");
      await saveExercise(page);

      await author.goto("/exercises");
      await author.locator(".exercise-row").filter({ hasText: "Seeded exercise 2" }).locator("a[id^='edit-']").first().click();
      await expect(author.locator("#tablature-staff .tab-cell").first()).toBeVisible();
      await expect(editorTabs(author)).toHaveText(["Position 5", "Legato", "Alternate"]);
    } finally {
      // Publications are global: leave none behind for the specs that count them.
      if (planId) await withdrawPublication(author, planId);
      await authorContext.close();
    }
  });
});

// US5 (049): keyboard and screen-reader use of the tab strip and the switchers, in both languages,
// from 320 to 1440 points (SC-006, quickstart § 3 step 9).
const LANGUAGES = [
  {
    locale: "pt-BR",
    tablist: "Tablaturas",
    switcher: "Variações",
    earlier: (label: string) => `Mover ${label} para antes`,
    later: (label: string) => `Mover ${label} para depois`,
    duplicate: (label: string) => `Duplicar ${label}`,
    remove: (label: string) => `Remover ${label}`,
    announce: (label: string, position: number, total: number) => `${label}, ${position} de ${total}`,
  },
  {
    locale: "en-US",
    tablist: "Tablatures",
    switcher: "Variations",
    earlier: (label: string) => `Move ${label} earlier`,
    later: (label: string) => `Move ${label} later`,
    duplicate: (label: string) => `Duplicate ${label}`,
    remove: (label: string) => `Remove ${label}`,
    announce: (label: string, position: number, total: number) => `${label}, ${position} of ${total}`,
  },
] as const;

const VIEWPORTS = [
  { name: "320 px", width: 320, height: 800 },
  { name: "1440 px", width: 1440, height: 900 },
];

// Eight tablatures with the longest label the editor accepts (40 characters).
const LONG_LABELS = Array.from({ length: 8 }, (_, i) => `Long variation label number ${i + 1} wide`.padEnd(40, "x").slice(0, 40));
const LONG_VARIATIONS: SeedVariation[] = LONG_LABELS.map((label) => ({ label, notes: [[1, 1, 5, null]] }));

async function expectNoAxeViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

/** A ring (outline or shadow) shows on the focused element. */
async function expectFocusRing(page: Page, selector: string) {
  const ring = await page.locator(selector).evaluate((node) => {
    const style = getComputedStyle(node);
    return (style.outlineStyle !== "none" && parseFloat(style.outlineWidth) > 0) || style.boxShadow !== "none";
  });
  expect(ring, `${selector} focus ring`).toBe(true);
}

async function expectTabHeights(page: Page, selector: string, min = 44) {
  const heights = await page.locator(selector).evaluateAll((nodes) => nodes.map((node) => node.getBoundingClientRect().height));
  expect(heights.length).toBeGreaterThan(0);
  for (const height of heights) expect(height).toBeGreaterThanOrEqual(min - 0.5);
}

/** The strip stays inside the viewport and the page never scrolls sideways. */
async function expectStripContained(page: Page, selector: string) {
  await expectNoPageHScroll(page);
  const box = await page.locator(selector).boundingBox();
  const width = page.viewportSize()!.width;
  expect(box, `${selector} box`).not.toBeNull();
  expect(box!.x + box!.width).toBeLessThanOrEqual(width + 0.5);
}

for (const lang of LANGUAGES) {
  test.describe(`accessibility (${lang.locale})`, () => {
    test.use({ locale: lang.locale });

    test.describe("editor", () => {
      test.beforeEach(async ({ page }) => {
        await signInEditor(page);
        await openNewExercise(page);
        await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();
        await fillExercise(page, { name: "Keyboard variations" });
      });

      test("author, rename, reorder, duplicate, remove and switch with the keyboard alone", async ({ page }) => {
        const label = page.locator("#tablature-label");

        // Name the first tablature, then add a blank one through the dialog, all from the keyboard.
        await label.focus();
        await page.keyboard.type("A");
        await expect(editorTabs(page)).toHaveText(["A"]);

        await page.locator("#tablature-add").focus();
        await page.keyboard.press("Enter");
        await expect(page.locator("#tablature-add-dialog")).toBeVisible();
        await expect(page.locator("#tablature-add-blank")).toBeFocused();
        await page.keyboard.press("Enter");
        await expect(page.locator("#tablature-add-dialog")).toBeHidden();
        await expect(editorTabs(page)).toHaveCount(2);

        await label.focus();
        await label.press("ControlOrMeta+A");
        await page.keyboard.type("B");
        await expect(editorTabs(page)).toHaveText(["A", "B"]);

        // Reorder with the move button (Space, as well as Enter, activates it).
        await page.locator("#tablature-move-earlier").focus();
        await page.keyboard.press("Space");
        await expect(editorTabs(page)).toHaveText(["B", "A"]);
        await expect(page.locator("#tablature-move-earlier")).toBeDisabled();
        await expect(page.locator("#tablature-variations-announce")).toHaveText(lang.announce("B", 1, 2));

        // Duplicate, then remove the copy (blank, so it goes at once).
        await page.locator("#tablature-duplicate").focus();
        await page.keyboard.press("Enter");
        await expect(editorTabs(page)).toHaveCount(3);
        await page.locator("#tablature-remove").focus();
        await page.keyboard.press("Enter");
        await expect(editorTabs(page)).toHaveText(["B", "A"]);

        // Switch with the arrows and Enter: the arrows only move focus, Enter selects.
        await editorTab(page, 0).focus();
        await page.keyboard.press("Enter");
        await expect(editorTab(page, 0)).toHaveAttribute("aria-selected", "true");
        await page.keyboard.press("ArrowRight");
        await expect(editorTab(page, 1)).toBeFocused();
        await expect(editorTab(page, 0)).toHaveAttribute("aria-selected", "true");
        await page.keyboard.press("Enter");
        await expect(editorTab(page, 1)).toHaveAttribute("aria-selected", "true");
        await expect(page.locator("#tablature-variations-announce")).toHaveText(lang.announce("A", 2, 2));
        await page.keyboard.press("Home");
        await expect(editorTab(page, 0)).toBeFocused();
        await page.keyboard.press("End");
        await expect(editorTab(page, 1)).toBeFocused();
        await page.keyboard.press("ArrowRight");
        await expect(editorTab(page, 0)).toBeFocused();
        await page.keyboard.press("Space");
        await expect(editorTab(page, 0)).toHaveAttribute("aria-selected", "true");
        await expect(page.locator("#tablature-variations-announce")).toHaveText(lang.announce("B", 1, 2));
        await expect(editorTab(page, 0)).toHaveAttribute("tabindex", "0");
        await expect(editorTab(page, 1)).toHaveAttribute("tabindex", "-1");

        // The result saves from the keyboard too.
        await page.locator("#save-exercise").focus();
        await page.keyboard.press("Enter");
        await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
        await page.reload();
        await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();
        await expect(editorTabs(page)).toHaveText(["B", "A"]);
      });

      test("the tablist and the icon buttons have accessible names, the live region reads the selection", async ({ page }) => {
        await page.locator("#tablature-label").fill("Position 5");
        await addTablature(page, "blank");
        await page.locator("#tablature-label").fill("Legato");

        const tablist = page.getByRole("tablist", { name: lang.tablist });
        await expect(tablist).toHaveAttribute("id", "tablature-tabs");
        await expect(tablist.getByRole("tab")).toHaveText(["Position 5", "Legato"]);
        await expect(page.getByRole("tab", { name: "Legato" })).toHaveAttribute("aria-selected", "true");

        const names = (label: string) => [
          ["#tablature-move-earlier", lang.earlier(label)],
          ["#tablature-move-later", lang.later(label)],
          ["#tablature-duplicate", lang.duplicate(label)],
          ["#tablature-remove", lang.remove(label)],
        ] as const;
        for (const [selector, name] of names("Legato")) {
          await expect(page.locator(selector)).toHaveAttribute("aria-label", name);
          await expect(page.getByRole("button", { name })).toHaveCount(1);
        }

        await editorTab(page, 0).click();
        for (const [selector, name] of names("Position 5")) await expect(page.locator(selector)).toHaveAttribute("aria-label", name);

        const live = page.locator("#tablature-variations-announce");
        await expect(live).toHaveAttribute("aria-live", "polite");
        await expect(live).toHaveText(lang.announce("Position 5", 1, 2));
        await editorTab(page, 1).click();
        await expect(live).toHaveText(lang.announce("Legato", 2, 2));
      });

      test("tabs show a focus ring and are at least 44 points tall", async ({ page }) => {
        await addTablature(page, "blank");
        await editorTab(page, 0).focus();
        await page.keyboard.press("ArrowRight");
        await expect(editorTab(page, 1)).toBeFocused();
        await expectFocusRing(page, "#tablature-tab-1");
        await expectTabHeights(page, "#tablature-tabs [role=tab]");
        await expectTablatureControlsLargeEnough(page);
      });
    });

    test.describe("practice", () => {
      test.beforeEach(async ({ page }) => {
        await page.clock.install({ time: TUESDAY_NOON });
        await signInFresh(page);
      });

      test("switch variation with the keyboard alone and hear the selection", async ({ page }) => {
        await seedVariations(page, [...POSITION_5_AND_LEGATO, { label: "Alternate", notes: [[3, 3, 5, null]] }]);
        await openPractice(page);

        const tablist = page.getByRole("tablist", { name: lang.switcher });
        await expect(tablist).toHaveAttribute("id", "practice-tablature-switcher");
        await expect(tablist.getByRole("tab")).toHaveText(["Position 5", "Legato", "Alternate"]);
        await expect(practiceTab(page, 0)).toHaveAttribute("tabindex", "0");
        await expect(practiceTab(page, 1)).toHaveAttribute("tabindex", "-1");
        await expect(practiceTab(page, 0)).toHaveAttribute("aria-controls", "practice-tablature");

        await practiceTab(page, 0).focus();
        await page.keyboard.press("ArrowLeft");
        await expect(practiceTab(page, 2)).toBeFocused();
        await page.keyboard.press("Enter");
        await expect(practiceTab(page, 2)).toHaveAttribute("aria-selected", "true");
        await expect(page.locator("#practice-tablature-announce")).toHaveText(lang.announce("Alternate", 3, 3));
        await expect(page.locator("#practice-tablature-announce")).toHaveAttribute("aria-live", "polite");
        await expect(page.locator("#practice-tablature .tab-row[data-string='3'] .tab-cell[data-position='3']")).toHaveText("5");

        await page.keyboard.press("Home");
        await page.keyboard.press("Space");
        await expect(practiceTab(page, 0)).toHaveAttribute("aria-selected", "true");
        await expect(page.locator("#practice-tablature-announce")).toHaveText(lang.announce("Position 5", 1, 3));

        // Choosing the current tab again announces nothing new.
        await page.keyboard.press("Enter");
        await expect(page.locator("#practice-tablature-announce")).toHaveText(lang.announce("Position 5", 1, 3));

        await expectFocusRing(page, "#practice-tablature-tab-0");
        await expectTabHeights(page, "#practice-tablature-switcher [role=tab]");
      });
    });
  });
}

for (const viewport of VIEWPORTS) {
  test.describe(`two tablatures at ${viewport.name}`, () => {
    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width: viewport.width, height: viewport.height });
    });

    test("the editor strip holds eight long labels without a sideways page scroll", async ({ page }) => {
      await signInEditor(page);
      await openNewExercise(page);
      await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();
      await page.locator("#tablature-label").fill(LONG_LABELS[0]!);
      for (const label of LONG_LABELS.slice(1)) {
        await addTablature(page, "blank");
        await page.locator("#tablature-label").fill(label);
      }
      await expect(editorTabs(page)).toHaveCount(8);
      await expectStripContained(page, "#tablature-tabs");
      await expectTabHeights(page, "#tablature-tabs [role=tab]");
    });

    test("the practice switcher holds eight long labels without a sideways page scroll", async ({ page }) => {
      await page.clock.install({ time: TUESDAY_NOON });
      await signInFresh(page);
      await seedVariations(page, LONG_VARIATIONS);
      await openPractice(page);
      await expect(page.locator("#practice-tablature-switcher").getByRole("tab")).toHaveCount(8);
      await expectStripContained(page, "#practice-tablature-switcher");
      await expectTabHeights(page, "#practice-tablature-switcher [role=tab]");
    });

    test("axe finds nothing in the editor with two tablatures", async ({ page }) => {
      await signInEditor(page);
      await openNewExercise(page);
      await expect(page.locator("#tablature-staff .tab-cell").first()).toBeVisible();
      await page.locator("#tablature-label").fill("Position 5");
      await addTablature(page, "copy");
      await expect(editorTabs(page)).toHaveCount(2);
      await expectNoAxeViolations(page);
      await expectTablatureControlsLargeEnough(page);
    });

    test("axe finds nothing in practice with two tablatures", async ({ page }) => {
      await page.clock.install({ time: TUESDAY_NOON });
      await signInFresh(page);
      await seedVariations(page);
      await openPractice(page);
      await practiceTab(page, 1).click();
      await expect(page.locator("#practice-tablature-announce")).not.toHaveText("");
      await expectNoAxeViolations(page);
    });
  });
}
