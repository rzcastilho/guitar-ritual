import { expect, type Page } from "@playwright/test";

// Every interactive box is at least 44 x 44 CSS px (FR-013). A `::before` that extends past the
// element with negative insets (the compact chip) counts as part of its hit area.
export async function expectTargetsLargeEnough(page: Page, min = 44) {
  const small = await page.evaluate((min) => {
    return Array.from(document.querySelectorAll("a[href], button, input, select, textarea, [tabindex]:not([tabindex='-1'])"))
      .map((e) => {
        const rect = e.getBoundingClientRect();
        const before = getComputedStyle(e, "::before");
        const grow = (side: string) => (before.position === "absolute" ? Math.max(0, -parseFloat(before.getPropertyValue(side)) || 0) : 0);
        const r = {
          width: rect.width + grow("left") + grow("right"),
          height: rect.height + grow("top") + grow("bottom"),
        };
        return { e, r, s: getComputedStyle(e) };
      })
      // An element without a box (`hidden`, `display: none`) is not a target, whatever its `::before` says.
      .filter(({ e, r, s }) => e.getClientRects().length > 0 && r.width > 0 && r.height > 0 && s.visibility !== "hidden")
      // The skip link is off-screen until focused; it is measured while focused in keyboard.spec.ts.
      .filter(({ e }) => !e.classList.contains("skip-link"))
      // Staff cells of the tablature editor are exempt: dense by nature, with the number pad and arrow
      // buttons as the 44-pt way to do the same things (Principle V, 021 FR-015).
      .filter(({ e }) => !e.classList.contains("tab-cell"))
      // Pill segmented items are 36 by design, a documented exception (04 § 4.2).
      .filter(({ e }) => !e.closest(".segmented-pill"))
      .filter(({ r }) => r.width < min - 0.5 || r.height < min - 0.5)
      .map(({ e, r }) => `${e.outerHTML.slice(0, 60)} ${Math.round(r.width)}x${Math.round(r.height)}`);
  }, min);
  expect(small, "interactive boxes under 44x44").toEqual([]);
}
