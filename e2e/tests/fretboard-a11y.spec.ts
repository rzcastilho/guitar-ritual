import { test, expect } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { marked, openNewWithFretboard, pickMode, position } from "../support/fretboard";
import { TUESDAY_NOON, openPractice, seedPlan } from "../support/practice";

// US6: keyboard, screen reader (quickstart § 3 step 6).

const WCAG = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"];

test.use({ timezoneId: "America/Sao_Paulo" });

test.describe("editor", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await openNewWithFretboard(page);
    await pickMode(page, "scale");
  });

  test("Tab reaches every control with a visible focus ring", async ({ page }) => {
    const controls = page.locator(
      "#fretboard-editor button:not([disabled]), #fretboard-editor select, #fretboard-board",
    );
    const count = await controls.count();
    expect(count).toBeGreaterThan(30);

    // Every control is focusable and shows an outline when reached by keyboard.
    await page.locator("#fretboard-mode-blank").focus();
    const seen = new Set<string>();
    for (let i = 0; i < count + 10; i++) {
      await page.keyboard.press("Tab");
      const info = await page.evaluate(() => {
        const el = document.activeElement as HTMLElement;
        const inEditor = !!el?.closest("#fretboard-editor");
        const s = getComputedStyle(el);
        return { id: el?.id ?? "", inEditor, outline: s.outlineStyle !== "none" && parseFloat(s.outlineWidth) > 0 };
      });
      if (!info.inEditor) continue;
      expect(info.outline, `${info.id} shows focus`).toBe(true);
      seen.add(info.id);
    }
    for (const id of ["fretboard-mode-scale", "fretboard-root-0", "fretboard-scale", "degree-show-1", "degree-highlight-4",
      "quick-thirds", "fretboard-string-1", "fretboard-label-note", "fretboard-mirror", "fretboard-board"]) {
      expect(seen.has(id), `Tab reached #${id}`).toBe(true);
    }
  });

  test("toggles report their state and every control has a name", async ({ page }) => {
    for (const id of ["fretboard-mode-scale", "fretboard-root-0", "fretboard-string-3", "fretboard-label-interval", "fretboard-mirror", "degree-show-1", "degree-highlight-0"]) {
      await expect(page.locator(`#${id}`)).toHaveAttribute("aria-pressed", /true|false/);
    }
    await expect(page.locator("#fretboard-string-3")).toHaveAccessibleName(/3/);
    const unnamed = await page.locator("#fretboard-editor button, #fretboard-editor select").evaluateAll((nodes) =>
      nodes.filter((n) => !(n.getAttribute("aria-label") || n.textContent?.trim() || (n as HTMLSelectElement).labels?.length)).map((n) => n.id),
    );
    expect(unnamed).toEqual([]);
  });

  test("arrows on the board move the focused position and name it", async ({ page }) => {
    const board = page.locator("#fretboard-board");
    await expect(board).toHaveAttribute("tabindex", "0");
    await board.focus();
    await expect(board).toHaveAttribute("aria-activedescendant", "fb-pos-1-0");
    // Down to string 3 (G), Right to fret 2.
    await page.keyboard.press("ArrowDown");
    await page.keyboard.press("ArrowDown");
    await page.keyboard.press("ArrowRight");
    await page.keyboard.press("ArrowRight");
    await expect(board).toHaveAttribute("aria-activedescendant", "fb-pos-3-2");
    await expect(position(page, 3, 2)).toHaveAttribute("aria-label", /String G, fret 2, A, (root|raiz)|Corda G, casa 2, A/);
    await expect(position(page, 3, 2)).toHaveAttribute("data-focused", "true");
    // Edge: Up from string 1 does nothing.
    await page.keyboard.press("ArrowUp");
    await page.keyboard.press("ArrowUp");
    await page.keyboard.press("ArrowUp");
    await expect(board).toHaveAttribute("aria-activedescendant", "fb-pos-1-2");
    expect(await marked(page).count()).toBeGreaterThan(0);
  });

  test("axe finds no violations in the editor", async ({ page }) => {
    const results = await new AxeBuilder({ page }).include("#fretboard-editor").withTags(WCAG).analyze();
    expect(results.violations).toEqual([]);
  });
});

test("axe finds no violations in the session diagram", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [
    {
      day: 2,
      count: 1,
      duration_minutes: 10,
      tools: ["fretboard_scales"],
      fretboard: {
        mode: "scale", root: 0, scale: "major", chord: "major", chord_root: 0, extras: [], highlights: [0],
        strings: [true, true, true, true, true, true], label: "interval", mirrored: false,
      },
    },
  ]);
  await openPractice(page);
  await expect(page.locator("#practice-fretboard")).toBeVisible();
  const results = await new AxeBuilder({ page }).withTags(WCAG).analyze();
  expect(results.violations).toEqual([]);
});
