import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { SCREENS, isGated, isServed } from "../support/screens";
import { createExercise, signInFresh } from "../support/exercises";
import { addFromLibrary, openPlan } from "../support/plans";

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

// 012 FR-025: under reduced motion the saving spinner is static and the states do not transition.
test("the state elements have no animation or transition under reduced motion", async ({ page, context }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await signInFresh(page);
  await createExercise(page, { name: "Escalas", duration: "15" });
  await openPlan(page);
  await page.locator("#create-plan").click();
  await expect(page.locator("#day-1")).toBeVisible();
  await page.locator("#day-3-select").click();

  await context.setOffline(true);
  await addFromLibrary(page, "Escalas");
  await expect(page.locator("#offline-banner")).toBeVisible();

  const motion = await page.evaluate(() => {
    const selector = ".save-spinner, .save-indicator, .save-indicator *, #offline-banner, #offline-banner *, [data-pending='true']";
    return Array.from(document.querySelectorAll(selector)).flatMap((e) => {
      const s = getComputedStyle(e);
      const transition = s.transitionDuration.split(",").some((d) => parseFloat(d) > 0);
      return s.animationName !== "none" || transition ? [`${e.tagName}.${e.className} ${s.animationName} ${s.transitionDuration}`] : [];
    });
  });
  expect(motion).toEqual([]);
});
