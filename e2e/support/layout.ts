import { expect, type Page } from "@playwright/test";

// No horizontal scroll, no overlapping boxes, no clipped text.
export async function expectLayoutSound(page: Page) {
  const report = await page.evaluate(() => {
    const doc = document.documentElement;
    const overflow = doc.scrollWidth - doc.clientWidth;

    const visible = (e: Element) => {
      const r = e.getBoundingClientRect();
      const s = getComputedStyle(e);
      // `checkVisibility` also rejects content of a closed <details>, which keeps its box.
      return r.width > 0 && r.height > 0 && s.visibility !== "hidden" && s.display !== "none" && e.checkVisibility();
    };

    const leaves = Array.from(document.body.querySelectorAll("h1,h2,h3,p,li,a,button,span,label"))
      .filter(visible)
      // Skip the focus-revealed skip link, which sits off-screen until focused, and the
      // screen-reader-only text, which is clipped to a pixel by design.
      .filter((e) => !e.classList.contains("skip-link") && !e.classList.contains("sr-only") && !e.classList.contains("progress-sr-only"))
      // An inline link keeps its 44 px hit area as vertical padding on an inline box (018 R-16), so its
      // box may reach into the neighbouring lines of the sentence it belongs to by design.
      .filter((e) => !e.classList.contains("inline-link"))
      // The gallery exercise name keeps its 44 px hit area as a negative block margin, so its box
      // reaches into the "category · description" line under it by design (same rule as above).
      .filter((e) => !e.classList.contains("gallery-exercise-row-name"))
      // Decorative art (hidden from assistive tech) may layer shapes on purpose.
      .filter((e) => !e.closest('[aria-hidden="true"]'));

    // The part of a box that can be seen: a scroll region (the Plan week card) clips what is
    // scrolled out of it, so only the box inside every clipping ancestor counts.
    const shown = (e: Element) => {
      const r = e.getBoundingClientRect();
      let left = r.left, top = r.top, right = r.right, bottom = r.bottom;
      for (let p = e.parentElement; p && p !== document.body; p = p.parentElement) {
        const s = getComputedStyle(p);
        if (s.overflowX === "visible" && s.overflowY === "visible") continue;
        const c = p.getBoundingClientRect();
        if (s.overflowX !== "visible") { left = Math.max(left, c.left); right = Math.min(right, c.right); }
        if (s.overflowY !== "visible") { top = Math.max(top, c.top); bottom = Math.min(bottom, c.bottom); }
      }
      return { left, top, right, bottom };
    };

    // A sticky or fixed bar (the editor's Save bar, #52) layers over the content scrolled under it
    // by design, so a pair with exactly one box inside such a bar is not an overlap.
    const layered = (e: Element) => {
      for (let p: Element | null = e; p && p !== document.body; p = p.parentElement) {
        const position = getComputedStyle(p).position;
        if (position === "sticky" || position === "fixed") return p;
      }
      return null;
    };

    const overlaps: string[] = [];
    const boxes = leaves
      .filter((e) => !leaves.some((o) => o !== e && e.contains(o)))
      .map((e) => ({ e, r: shown(e) }))
      .filter(({ r }) => r.right - r.left > 0 && r.bottom - r.top > 0);
    for (let i = 0; i < boxes.length; i++) {
      for (let j = i + 1; j < boxes.length; j++) {
        const a = boxes[i].r;
        const b = boxes[j].r;
        const w = Math.min(a.right, b.right) - Math.max(a.left, b.left);
        const h = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
        if (layered(boxes[i].e) !== layered(boxes[j].e)) continue;
        if (w > 1 && h > 1) overlaps.push(`${boxes[i].e.outerHTML.slice(0, 60)} x ${boxes[j].e.outerHTML.slice(0, 60)}`);
      }
    }

    const clipped = leaves
      .filter((e) => {
        const s = getComputedStyle(e);
        const clips = s.overflow !== "visible" || s.overflowX !== "visible" || s.overflowY !== "visible";
        return clips && (e.scrollWidth > e.clientWidth + 1 || e.scrollHeight > e.clientHeight + 1);
      })
      .map((e) => e.outerHTML.slice(0, 60));

    return { overflow, overlaps, clipped };
  });

  expect(report.overflow, "horizontal scroll").toBeLessThanOrEqual(0);
  expect(report.overlaps, "overlapping boxes").toEqual([]);
  expect(report.clipped, "clipped text").toEqual([]);
}

/** Widths the layout rules of the Plan screen are checked at (quickstart § 4). */
export const PLAN_WIDTHS = [320, 375, 768, 1024, 1440, 1920] as const;

/** The page itself never scrolls sideways; inner scroll regions are allowed to. */
export async function expectNoPageHScroll(page: Page) {
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(overflow, "page-level horizontal scroll").toBeLessThanOrEqual(0);
}

/** Widths the Practice screen is checked at (016 quickstart). */
export const PRACTICE_WIDTHS = PLAN_WIDTHS;

/** Bounding boxes of the three practice columns. */
export async function practiceColumnRects(page: Page) {
  const rect = async (selector: string) => (await page.locator(selector).boundingBox())!;
  return {
    list: await rect("#practice-blocks-column"),
    main: await rect("#practice-main"),
    tools: await rect("#practice-tools-column"),
  };
}
