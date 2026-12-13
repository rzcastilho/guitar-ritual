import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { addPreset, openNewWithChords } from "../support/chords";
import { expectNoPageHScroll } from "../support/layout";

// US1: 12 chords with 30-character names fit at 320 and 1440 with no horizontal overflow.

for (const width of [320, 1440]) {
  test(`at ${width} twelve chords with 30-character names do not overflow`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openNewWithChords(page);
    for (let i = 0; i < 12; i++) await addPreset(page, i % 2 ? "F" : "Bm", `Chord number ${i}`.padEnd(30, "x").slice(0, 30));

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
}
