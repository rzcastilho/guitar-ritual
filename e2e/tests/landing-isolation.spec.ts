import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { isGated } from "../support/screens";

// 017 FR-013: the landing page's classes and visual effects appear nowhere else.

const OTHER_SCREENS = ["/sign-in", "/terms", "/privacy", "/offline", "/this-path-does-not-exist", "/__test__/boom", "/plan", "/exercises", "/exercises/new", "/practice"];

for (const path of OTHER_SCREENS) {
  test(`${path} carries none of the landing-only styling`, async ({ page }) => {
    if (isGated(path)) await signIn(page, { sub: "e2e-landing-isolation" });
    await page.goto(path);
    await page.locator("h1").first().waitFor();

    const found = await page.evaluate(() => {
      const classes: string[] = [];
      const radii: string[] = [];
      const clips: string[] = [];
      const glows: string[] = [];
      for (const el of Array.from(document.querySelectorAll<HTMLElement>("body *"))) {
        for (const name of Array.from(el.classList)) if (name.startsWith("landing-")) classes.push(name);
        const style = getComputedStyle(el);
        const radius = [style.borderTopLeftRadius, style.borderTopRightRadius, style.borderBottomLeftRadius, style.borderBottomRightRadius];
        if (radius.some((r) => r === "20px" || r === "28px")) radii.push(el.tagName + "." + el.className);
        if (style.backgroundClip === "text" || style.getPropertyValue("-webkit-background-clip") === "text") clips.push(el.tagName + "." + el.className);
        if (/40px -8px|140px -40px/.test(style.boxShadow)) glows.push(el.tagName + "." + el.className);
      }
      return { classes, radii, clips, glows };
    });

    expect(found).toEqual({ classes: [], radii: [], clips: [], glows: [] });
  });
}
