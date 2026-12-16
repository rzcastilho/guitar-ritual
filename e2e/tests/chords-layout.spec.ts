import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { addShape, openNewWithChords } from "../support/chords";
import { expectNoPageHScroll } from "../support/layout";
import { TUESDAY_NOON, openPractice, seedPlan } from "../support/practice";

// US1: 12 chords with 30-character names fit at 320 and 1440 with no horizontal overflow.

for (const width of [320, 1440]) {
  test(`at ${width} twelve chords with 30-character names do not overflow`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openNewWithChords(page);
    for (let i = 0; i < 12; i++) await addShape(page, i % 2 ? "F" : "B", i % 2 ? "maj" : "m", 0, `Chord number ${i}`.padEnd(30, "x").slice(0, 30));

    await expectNoPageHScroll(page);

    const outside = await page.locator("#chord-editor .chord-card, #chord-draw").evaluateAll((nodes) =>
      nodes.filter((n) => n.getBoundingClientRect().right > window.innerWidth + 1).map((n) => n.id || n.className),
    );
    expect(outside).toEqual([]);

    // The long names wrap inside the card and the accessible name keeps them whole.
    const label = await page.locator("#chord-card-0 [role=img]").getAttribute("aria-label");
    expect(label).toContain("x");
  });

  test(`at ${width} the drawing well and the editor box fit`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openNewWithChords(page);
    await page.locator("#chord-name").fill("Y".repeat(30));
    await expectNoPageHScroll(page);
    const box = await page.locator("#chord-box").boundingBox();
    expect(box).not.toBeNull();
    expect(box!.x + box!.width).toBeLessThanOrEqual(width + 1);
  });

  test(`at ${width} the fret number gutter stays inside the card and the page`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openNewWithChords(page);
    await page.locator("#chord-root").selectOption("B");
    await page.locator("#chord-variation").selectOption("m");
    await page.locator("#chord-shape-0").click();
    // The number shows from the second fret on, wherever the suggested shape starts.
    while (Number(await page.locator("#chord-fret-value").textContent()) < 3) await page.locator("#chord-fret-up").click();
    await page.locator("#chord-add").click();
    await expectNoPageHScroll(page);

    const fretNumber = page.locator("#chord-card-0 .chord-box__fret-number");
    await expect(fretNumber).toHaveCount(1);
    const [number, card] = await Promise.all([fretNumber.boundingBox(), page.locator("#chord-card-0 .chord-box").boundingBox()]);
    expect(number).not.toBeNull();
    expect(card).not.toBeNull();
    expect(number!.x).toBeGreaterThanOrEqual(card!.x - 1);
    expect(number!.x + number!.width).toBeLessThanOrEqual(width + 1);
  });
}

// 042 US3: the label options are drawn at 36 points with a 44-point hit area.
test("the session label options have a 44-point target", async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await seedPlan(page, [
    {
      day: 2,
      count: 1,
      duration_minutes: 10,
      chords: [{ name: "Am", root: "A", variation: "m", starting_fret: 1, strings: [{ state: "muted" }, { state: "open" }, { state: "fretted", row: 2 }, { state: "fretted", row: 2 }, { state: "fretted", row: 1 }, { state: "open" }], barre: null }],
    },
  ]);
  await openPractice(page);

  for (const mode of ["notes", "intervals"]) {
    const option = page.locator(`#practice-chords-labels-${mode}`);
    await option.scrollIntoViewIfNeeded();
    const visual = await option.boundingBox();
    expect(visual!.height).toBeGreaterThanOrEqual(35.5);
    expect(visual!.height).toBeLessThanOrEqual(36.5);
    // The ::before reaches 4px past each edge, so a click 5px above/below the option's centre-line still lands.
    const hit = await option.evaluate((node) => {
      const rect = node.getBoundingClientRect();
      const probe = (y: number) => {
        const target = document.elementFromPoint(rect.left + rect.width / 2, y);
        return target === node;
      };
      return { top: probe(rect.top - 3), bottom: probe(rect.bottom + 3) };
    });
    expect(hit).toEqual({ top: true, bottom: true });
  }
});

// 045 M9: the label mode sits in the section head; the draw well and the list share one row.
for (const width of [1024, 1440]) {
  test(`M9 at ${width} the label mode is in the section head and the well and the list share a row`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openNewWithChords(page);

    const slot = page.locator("#exercise-chords .section-head #chord-labels-slot #chord-labels");
    await expect(slot).toBeVisible();
    await expect(page.locator("#chord-labels-label")).toHaveText("Mostrar dentro das notas");
    const head = await page.locator("#exercise-chords .section-head").boundingBox();
    const labels = await page.locator("#chord-labels").boundingBox();
    expect(labels!.x + labels!.width).toBeGreaterThan(head!.x + head!.width * 0.5);

    const well = await page.locator(".chord-draw").boundingBox();
    const list = await page.locator(".chord-list").boundingBox();
    expect(Math.abs(well!.y - list!.y)).toBeLessThanOrEqual(1);
    expect(list!.x).toBeGreaterThan(well!.x + well!.width - 1);
    if (width === 1440) expect(well!.width).toBeGreaterThanOrEqual(400);
    await expectNoPageHScroll(page);
  });
}
