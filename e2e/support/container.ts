import type { Page } from "@playwright/test";

/** Left edge (px) of the brand lockup in the top bar; the landing page has its own lockup in `#landing-top-bar`. */
export async function brandX(page: Page): Promise<number> {
  const box = await page.locator("header .brand-lockup").first().boundingBox();
  if (!box) throw new Error("brand lockup not visible");
  return box.x;
}

/** Content box (left and width, padding excluded) of `<main>` or, on the landing page, of its container. */
export async function mainContentBox(page: Page): Promise<{ left: number; width: number }> {
  return page.evaluate(() => {
    const target = document.querySelector("#main .landing-container") ?? document.querySelector("#main");
    if (!target) throw new Error("no main element");
    const style = getComputedStyle(target);
    const box = target.getBoundingClientRect();
    const px = (value: string) => parseFloat(value) || 0;
    const left = px(style.paddingLeft) + px(style.borderLeftWidth);
    const right = px(style.paddingRight) + px(style.borderRightWidth);
    return { left: box.left + left, width: box.width - left - right };
  });
}

/**
 * Where the brand lockup should sit: the container is `1360 + 2 * 32` wide and centred in the room the
 * page leaves (a classic scrollbar gutter takes part of the viewport), and the lockup is inset by its
 * 32 px padding. With no gutter this is 40 at 1440.
 */
export async function expectedBrandX(page: Page): Promise<number> {
  return page.evaluate(() => {
    const bar = document.querySelector("#top-bar, #landing-top-bar");
    if (!bar) throw new Error("no top bar");
    return (bar.clientWidth - 1424) / 2 + 32;
  });
}
