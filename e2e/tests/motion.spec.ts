import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { SCREENS, isGated, isServed } from "../support/screens";

for (const path of SCREENS) {
  test(`120 ms control transitions are off under reduced motion on ${path}`, async ({ page, request }) => {
    test.skip(!(await isServed(request, path)), "screen not served yet");
    await page.emulateMedia({ reducedMotion: "reduce" });
    if (isGated(path)) await signIn(page);
    await page.goto(path);

    const slow = await page.evaluate(() => {
      const toMs = (v: string) => v.split(",").map((p) => (p.trim().endsWith("ms") ? parseFloat(p) : parseFloat(p) * 1000));
      return Array.from(document.querySelectorAll("*")).flatMap((e) => {
        const s = getComputedStyle(e);
        const longest = Math.max(...toMs(s.animationDuration), ...toMs(s.transitionDuration));
        return longest > 0.01 || Math.max(...toMs(s.transitionDuration)) > 0 ? [`${e.tagName} ${longest}ms`] : [];
      });
    });
    expect(slow).toEqual([]);
    await expect(page.locator("#nprogress, .topbar, canvas#topbar")).toHaveCount(0);
  });
}
