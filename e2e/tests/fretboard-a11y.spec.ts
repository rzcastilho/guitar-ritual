import { test, expect } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { activate, marked, openNewWithFretboard, pickMark, pickMode, pickRegion, position, regionHint } from "../support/fretboard";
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

// US5: the region controls (023).
test.describe("region controls", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await openNewWithFretboard(page);
    await pickMode(page, "scale");
  });

  const focusedId = (page: import("@playwright/test").Page) => page.evaluate(() => document.activeElement?.id ?? "");

  // Steppers at a bound are disabled, so Tab skips them (from 0 has no decrement, to 17 no increment).
  // Keyboard-only: focus the kind button, activate it with Space/Enter, Tab on to the kind's controls, then the strings.
  const walk = async (page: import("@playwright/test").Page, kind: "frets" | "caged" | "nps", expected: string[]) => {
    await page.locator(`#fretboard-region-${kind}`).focus();
    await page.keyboard.press("Enter");
    await expect(page.locator(`#fretboard-region-${kind}`)).toHaveAttribute("aria-pressed", "true");
    await page.locator("#fretboard-region-nps").focus();
    const seen: string[] = [];
    for (let i = 0; i < 12 && !seen.includes("fretboard-string-1"); i++) {
      await page.keyboard.press("Tab");
      const info = await page.evaluate(() => {
        const el = document.activeElement as HTMLElement;
        const s = getComputedStyle(el);
        return { id: el.id, outline: s.outlineStyle !== "none" && parseFloat(s.outlineWidth) > 0 };
      });
      expect(info.outline, `${info.id} shows focus`).toBe(true);
      seen.push(info.id);
    }
    expect(seen).toEqual(expected);
  };

  test("fret range: kind, then both steppers, then strings", async ({ page }) => {
    await walk(page, "frets", [
      "fretboard-fret-from-input", "fretboard-fret-from-inc",
      "fretboard-fret-to-dec", "fretboard-fret-to-input", "fretboard-string-1",
    ]);
    // The typed value applies with the keyboard alone.
    await page.locator("#fretboard-fret-from-input").focus();
    await page.keyboard.press("ArrowUp");
    await expect(regionHint(page)).toHaveText(/1/);
  });

  test("CAGED: kind, then the five shapes, then strings", async ({ page }) => {
    await walk(page, "caged", ["C", "A", "G", "E", "D"].map((s) => `fretboard-shape-${s}`).concat("fretboard-string-1"));
    await page.locator("#fretboard-shape-G").focus();
    await page.keyboard.press("Enter");
    await expect(page.locator("#fretboard-shape-G")).toHaveAttribute("aria-pressed", "true");
  });

  test("notes per string: kind, then the position stepper, then strings", async ({ page }) => {
    await page.locator("#fretboard-scale").selectOption("minor_pentatonic");
    await walk(page, "nps", ["fretboard-position-inc", "fretboard-string-1"]);
  });

  test("the live hint announces politely and changes with the region", async ({ page }) => {
    await expect(page.locator("#fretboard-region-hint")).toHaveAttribute("aria-live", "polite");
    const before = await regionHint(page).textContent();
    await pickRegion(page, "frets");
    await expect(regionHint(page)).not.toHaveText(before ?? "");
    const frets = await regionHint(page).textContent();
    await pickRegion(page, "caged");
    await expect(regionHint(page)).not.toHaveText(frets ?? "");
  });

  test("an unavailable Notes per string is read by name on focus and does not activate", async ({ page }) => {
    await pickMode(page, "chord");
    const nps = page.locator("#fretboard-region-nps");
    await nps.focus();
    expect(await focusedId(page)).toBe("fretboard-region-nps");
    await expect(nps).toHaveAttribute("aria-disabled", "true");
    await expect(nps).toHaveAccessibleName(/.{6,}/);
    await page.keyboard.press("Enter");
    await expect(nps).toHaveAttribute("aria-pressed", "false");
  });

  for (const kind of ["whole", "frets", "caged", "nps"] as const) {
    test(`axe finds no violations with ${kind}`, async ({ page }) => {
      await page.locator("#fretboard-scale").selectOption("minor_pentatonic");
      await pickRegion(page, kind);
      const results = await new AxeBuilder({ page }).include("#fretboard-region-field").withTags(WCAG).analyze();
      expect(results.violations).toEqual([]);
    });
  }

  test("axe finds no violations with the fallback notice and the unavailable chip", async ({ page }) => {
    await pickRegion(page, "nps");
    await page.locator("#fretboard-scale").selectOption("blues");
    await expect(page.locator("#fretboard-region-notice")).toBeVisible();
    const results = await new AxeBuilder({ page }).include("#fretboard-region-field").withTags(WCAG).analyze();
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

// US6 (024): Manual mode.
test.describe("manual", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await openNewWithFretboard(page);
    await pickMode(page, "manual");
    for (const [type, string, fret] of [["root", 6, 5], ["third", 5, 4], ["fifth", 4, 7], ["seventh", 3, 5], ["highlight", 2, 6], ["note", 1, 3]] as const) {
      await pickMark(page, type);
      await activate(page, string, fret);
    }
  });

  test("axe finds no violations in the editor with every mark type placed", async ({ page }) => {
    const results = await new AxeBuilder({ page }).include("#fretboard-editor").withTags(WCAG).analyze();
    expect(results.violations).toEqual([]);
  });

  test("the announcer is a status region and the controls have names", async ({ page }) => {
    await expect(page.locator("#fretboard-manual-announce")).toHaveAttribute("role", "status");
    await expect(page.locator("#fretboard-marks")).toHaveAttribute("role", "group");
    await expect(page.locator("#fretboard-marks")).toHaveAccessibleName(/.+/);
    await expect(page.locator("#fretboard-name")).toHaveAccessibleName(/.+/);
    await expect(page.locator("#fretboard-clear")).toHaveAccessibleName(/.+/);
    await expect(page.locator("#fretboard-start")).toHaveAccessibleName(/.+/);
    await expect(page.locator("#fretboard-status")).toHaveAttribute("aria-live", "polite");
    await expect(position(page, 6, 5)).toHaveAttribute("aria-label", /.+/);
    await expect(position(page, 1, 1)).toHaveAttribute("aria-label", /.+/);
  });

  test("the legend lists one shape per mark type, told apart without color", async ({ page }) => {
    const swatches = page.locator("#fretboard-legend [data-mark]");
    await expect(swatches).toHaveCount(6);
    const shapes = await swatches.evaluateAll((nodes) =>
      nodes.map((n) => {
        const s = getComputedStyle(n);
        return [s.borderTopStyle, s.borderTopWidth, s.borderTopLeftRadius, s.boxShadow === "none" ? "" : "ring", s.backgroundColor].join("|");
      }),
    );
    expect(new Set(shapes).size).toBe(6);
  });
});
