import { expect, type Page } from "@playwright/test";

// Minimum space between a control's border box and its label, in px (ui-contract § 1).
export const MIN_LABEL_INSET = 12;

// Upper bound for the app header at the 390 px viewport (ui-contract § 2).
// 045 (M23): the nav wraps instead of scrolling, so the phone header may take a third row.
export const MAX_COMPACT_HEADER_HEIGHT = 180;

const BUTTON_SCOPE = "button, a.primary-button, a.secondary-button, a.outline-button, a.action-link";

export type InsetViolation = { control: string; left: number; right: number; singleLine: boolean };

// Measures the label inset of every visible button-like control. The label is the control's own
// text nodes, so `.sr-only` descendants are left out and icon-only controls (no visible text) are
// exempt. Returns the controls whose left/right inset is under `min` or whose label wraps.
export async function labelInsetViolations(
  page: Page,
  { scope = BUTTON_SCOPE, min = MIN_LABEL_INSET }: { scope?: string; min?: number } = {},
): Promise<InsetViolation[]> {
  return page.evaluate(
    ({ scope, min }) => {
      const visible = (e: Element) => {
        const r = e.getBoundingClientRect();
        const s = getComputedStyle(e);
        return r.width > 0 && r.height > 0 && s.visibility !== "hidden" && s.display !== "none" && e.checkVisibility();
      };

      const textRects = (root: Element): DOMRect[] => {
        const rects: DOMRect[] = [];
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
          acceptNode: (node) => {
            if (!node.textContent || node.textContent.trim() === "") return NodeFilter.FILTER_REJECT;
            const parent = node.parentElement;
            if (parent && parent.closest(".sr-only") && root.contains(parent.closest(".sr-only"))) {
              return NodeFilter.FILTER_REJECT;
            }
            return NodeFilter.FILTER_ACCEPT;
          },
        });
        for (let n = walker.nextNode(); n; n = walker.nextNode()) {
          const range = document.createRange();
          range.selectNodeContents(n);
          for (const r of Array.from(range.getClientRects())) if (r.width > 0 && r.height > 0) rects.push(r);
        }
        return rects;
      };

      const describe = (e: Element) => `${e.tagName.toLowerCase()}${e.id ? `#${e.id}` : ""}: ${(e.textContent ?? "").trim().slice(0, 40)}`;

      const found: { control: string; left: number; right: number; singleLine: boolean }[] = [];
      for (const el of Array.from(document.querySelectorAll(scope)).filter(visible)) {
        const rects = textRects(el);
        if (rects.length === 0) continue; // icon-only
        const box = el.getBoundingClientRect();
        const left = Math.min(...rects.map((r) => r.left)) - box.left;
        const right = box.right - Math.max(...rects.map((r) => r.right));
        // One line: every text box overlaps the first vertically (a smaller count pill beside the
        // label sits on the same line with a different top).
        const first = rects[0];
        const singleLine = rects.every((r) => r.top < first.bottom - 1 && r.bottom > first.top + 1);
        if (left < min || right < min || !singleLine) found.push({ control: describe(el), left, right, singleLine });
      }
      return found;
    },
    { scope, min },
  );
}

// Asserts every button-like control on the page keeps its label on one line, inset from the edges.
export async function expectLabelInset(page: Page, options?: { scope?: string; min?: number }) {
  expect(await labelInsetViolations(page, options), "button label inset").toEqual([]);
}

// Height of the app header in px.
export async function headerHeight(page: Page): Promise<number> {
  return page.evaluate(() => document.querySelector("header#top-bar")?.getBoundingClientRect().height ?? 0);
}

// Asserts the app header stays within the compact budget (use at the 390 px viewport).
export async function expectCompactHeader(page: Page, max = MAX_COMPACT_HEADER_HEIGHT) {
  expect(await headerHeight(page), "header height").toBeLessThanOrEqual(max);
}
