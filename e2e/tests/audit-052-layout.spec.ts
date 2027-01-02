import { test, expect, type Page } from "@playwright/test";
import { installFakePlayer } from "../support/clip_player";
import { expectNoPageHScroll } from "../support/layout";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import { emulateScheme, type Scheme } from "../support/theme";

// Issue #52: the practice session and the exercise editor audit. Guards against the overflow and
// layout defects it found coming back: no button text spills out of its box, nothing leaves its
// card, and the layout decisions of the fix (tools under the timer, editor section order, sticky
// save, clip player opened on demand) hold.

test.use({ timezoneId: "America/Sao_Paulo" });

const SCALE = {
  mode: "scale",
  root: 0,
  scale: "major",
  chord: "major",
  chord_root: 0,
  extras: [],
  highlights: [0],
  strings: [true, true, true, true, true, true],
  label: "interval",
  mirrored: false,
};

const MATERIAL = {
  day: 2,
  count: 2,
  duration_minutes: 10,
  tools: ["metronome", "fretboard_scales"],
  fretboard: SCALE,
  tablature: { signature: "4/4" as const, measures: 2, notes: [[1, 1, 5, null], [2, 3, 7, "h"]] as [number, number, number, string | null][] },
  clips: [{ video_id: "dQw4w9WgXcQ", start: 10, end: 40, name: "Solo", loop: false }],
};

const WIDTHS = [1440, 320] as const;
const SCHEMES: Scheme[] = ["light", "dark"];

/** Buttons whose content is wider or taller than the button, and boxes that leave their card. */
async function spills(page: Page) {
  return page.evaluate(() => {
    const shown = (e: Element) => {
      const r = e.getBoundingClientRect();
      return r.width > 0 && r.height > 0 && (e as HTMLElement).checkVisibility();
    };
    // Inside a sideways scroll region (the tonic row, the fretboard) content may pass the box.
    const scrolls = (e: Element, stop: Element) => {
      for (let p = e.parentElement; p && p !== stop; p = p.parentElement) {
        const s = getComputedStyle(p);
        if (s.overflowX !== "visible" && s.overflowX !== "clip") return true;
      }
      return false;
    };
    // A fixed overlay (the metronome's mini bar, #122) is laid out against the viewport, not its card.
    const pinned = (e: Element, stop: Element) => {
      for (let p: Element | null = e; p && p !== stop; p = p.parentElement) {
        if (getComputedStyle(p).position === "fixed") return true;
      }
      return false;
    };
    const buttons = Array.from(document.querySelectorAll("#main button"))
      .filter(shown)
      .filter((b) => b.scrollWidth > b.clientWidth + 1)
      .map((b) => `${b.id || b.className}: ${b.scrollWidth} > ${b.clientWidth}`);
    const outside: string[] = [];
    for (const card of Array.from(document.querySelectorAll("#main .card")).filter(shown)) {
      const c = card.getBoundingClientRect();
      for (const e of Array.from(card.querySelectorAll("*")).filter(shown)) {
        if (scrolls(e, card) || pinned(e, card) || e.closest(".sr-only")) continue;
        const r = e.getBoundingClientRect();
        if (r.left < c.left - 1 || r.right > c.right + 1) {
          outside.push(`${card.id || card.className} > ${e.id || e.tagName.toLowerCase() + "." + e.className}`);
        }
      }
    }
    return { buttons, outside: outside.slice(0, 10) };
  });
}

async function expectContained(page: Page) {
  const report = await spills(page);
  expect(report.buttons, "button text wider than the button").toEqual([]);
  expect(report.outside, "boxes outside their card").toEqual([]);
  await expectNoPageHScroll(page);
}

async function openSeededExercise(page: Page) {
  await page.goto("/exercises");
  await page.locator("#exercises a[id^=edit-]").first().click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator("#tablature-editor")).toBeAttached();
  // The chord editor draws its box once its hook mounts: without the wait its overflow is missed.
  await expect(page.locator("#chord-box")).toBeVisible();
}

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await installFakePlayer(page);
  await signInFresh(page);
  await seedPlan(page, [MATERIAL]);
});

for (const width of WIDTHS) {
  for (const scheme of SCHEMES) {
    test(`/practice at ${width} ${scheme}: nothing spills`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await emulateScheme(page, scheme);
      await openPractice(page);
      await expectContained(page);
    });

    test(`/exercises/:id at ${width} ${scheme}: nothing spills`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await emulateScheme(page, scheme);
      await openSeededExercise(page);
      await expectContained(page);
    });
  }
}

test("practice at 320: the metronome mini bar stays inside the viewport with 44 px targets (#122)", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 900 });
  await openPractice(page);
  await page.evaluate(() => window.scrollTo(0, 0));
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-in-view", "false");
  const bar = page.locator("#metronome-mini");
  await expect(bar).toBeVisible();
  const box = (await bar.boundingBox())!;
  expect(box.x).toBeGreaterThanOrEqual(0);
  expect(box.x + box.width).toBeLessThanOrEqual(320);
  for (const id of ["metronome-mini-m1", "metronome-mini-p1", "metronome-mini-toggle"]) {
    const target = (await page.locator(`#${id}`).boundingBox())!;
    expect(target.width, id).toBeGreaterThanOrEqual(44);
    expect(target.height, id).toBeGreaterThanOrEqual(44);
  }
  await page.locator("#metronome-toggle").scrollIntoViewIfNeeded();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-in-view", "true");
  await expect(bar).toBeHidden();
});

test("practice: the tools card follows the timer in the main column", async ({ page }) => {
  for (const width of WIDTHS) {
    await page.setViewportSize({ width, height: 900 });
    await openPractice(page);
    const order = await page.locator("#practice-main").evaluate((main) => Array.from(main.children).map((c) => c.id));
    const focus = order.findIndex((id) => id === "practice-focus-slot");
    expect(focus).toBeGreaterThanOrEqual(0);
    expect(order[focus + 1]).toBe("practice-tools-column");
  }
});

test("practice: the selected block is in progress and only the next one is up next", async ({ page }) => {
  await openPractice(page);
  const meta = page.locator("#practice-blocks > li .practice-block-meta");
  await expect(meta.first()).toContainText(/Em andamento|In progress/);
  await expect(meta.nth(1)).toContainText(/Próximo|Up next/);
});

test("editor: sections in order, save stays in view, no player until a thumbnail is pressed", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await openSeededExercise(page);

  const ids = await page
    .locator("#exercise-fields > section, #exercise-fields > .card")
    .evaluateAll((cards) => cards.map((c) => c.id));
  const want = ["exercise-info", "clips-section", "audio-section", "exercise-tablature", "exercise-fretboard"];
  expect(ids.filter((id) => want.includes(id))).toEqual(want);

  await page.mouse.wheel(0, 3000);
  await expect(page.locator("#save-exercise-bottom")).toBeInViewport();

  await expect(page.locator("#clip-preview")).toBeHidden();
  const thumb = page.locator("#clips-section button.clip-thumb").first();
  await thumb.click();
  await expect(page.locator("#clip-preview")).toBeVisible();
  await expect(thumb).toHaveAttribute("aria-expanded", "true");
  await thumb.click();
  await expect(page.locator("#clip-preview")).toBeHidden();
});
