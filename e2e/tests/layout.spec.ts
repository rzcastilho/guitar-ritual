import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import { SCREENS, isGated, isServed } from "../support/screens";
import { expectLayoutSound } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";
import { addFromLibrary, failNextChange, openPlan, openPlanBoard, seedPlan, signInFresh } from "../support/plans";
import { createExercise } from "../support/exercises";
import { expectIndicator } from "../support/states";
import { expandText } from "../support/expansion";

for (const path of SCREENS) {
  for (const width of [320, 768, 1920]) {
    test(`${path} at ${width}px: sound layout, 44px targets, and +40% text`, async ({ page, request }) => {
      test.skip(!(await isServed(request, path)), "screen not served yet");
      await page.setViewportSize({ width, height: 900 });
      if (isGated(path)) await signIn(page);
      await page.goto(path);
      await expectLayoutSound(page);
      await expectTargetsLargeEnough(page);

      await expandText(page);
      await expectLayoutSound(page);
      await expectTargetsLargeEnough(page);
    });
  }
}

// The populated week, from the narrow single column to the wide side-by-side layout (FR-015).
for (const width of [320, 768, 1024, 1280, 1920]) {
  test(`/plan populated at ${width}px: no horizontal scroll, 44px targets`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openPlan(page);
    await seedPlan(page, [
      { day: 1, count: 3, duration_minutes: 15 },
      { day: 3, count: 2, duration_minutes: 30 },
    ]);
    await openPlanBoard(page);
    await expect(page.locator("#day-1 .plan-block")).toHaveCount(3);
    await expectLayoutSound(page);
    await expectTargetsLargeEnough(page);

    await page.locator("#day-1 .plan-block button").first().click();
    await expect(page.locator("#block-duration")).toBeVisible();
    await expectLayoutSound(page);
    await expectTargetsLargeEnough(page);
  });
}

// US3 / SC-003 / FR-012: the shared page structure on the five screens, 1920 down to 320.
const FIVE = [
  { path: "/sign-in", header: "#sign-in-layout" },
  { path: "/plan", header: "#plan-header" },
  { path: "/practice", header: "#practice-page-header" },
  { path: "/exercises", header: "#exercises-header" },
  { path: "/exercises/new", header: "#exercise-editor-header" },
];

for (const { path, header } of FIVE) {
  for (const width of [320, 375, 768, 1024, 1440, 1920]) {
    test(`${path} at ${width}px: shared page structure`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      if (isGated(path)) await signIn(page);
      await page.goto(path);

      await expectLayoutSound(page);
      await expectTargetsLargeEnough(page);

      const geometry = await page.evaluate((header) => {
        const rect = (sel: string) => document.querySelector(sel)!.getBoundingClientRect();
        const container = document.querySelector("main.fm-container")!;
        const cs = getComputedStyle(container);
        const topBar = document.querySelector(".top-bar")!.getBoundingClientRect();
        const main = container.getBoundingClientRect();
        const aside = document.querySelector(`${header} .page-header-aside`);
        // The sign-in layout has no page-header title; its aside checks do not apply.
        const title = document.querySelector(`${header} .page-header-main`)?.getBoundingClientRect() ?? { right: 0, bottom: 0 };
        const asideRect = aside?.getBoundingClientRect();
        return {
          // The stable scrollbar gutter (018 FR-014) is reserved outside the root box.
          vw: document.documentElement.getBoundingClientRect().width,
          topBarWidth: topBar.width,
          mainWidth: main.width,
          mainLeft: main.left,
          mainRight: main.right,
          paddingLeft: parseFloat(cs.paddingLeft),
          h1Count: document.querySelectorAll("h1").length,
          headerExists: !!document.querySelector(header),
          asideHasContent: !!aside && aside.children.length > 0 && asideRect!.width > 0,
          asideBesideTitle: !!asideRect && asideRect.left >= title.right - 1,
          asideBelowTitle: !!asideRect && asideRect.top >= title.bottom - 1,
        };
      }, header);

      expect(geometry.headerExists, "page header present").toBe(true);
      expect(geometry.h1Count, "one level-1 heading").toBe(1);
      expect(geometry.topBarWidth, "top-bar line spans the viewport").toBeCloseTo(geometry.vw, 0);
      // The container is 1360 of content plus its padding on each side (019 R-01).
      expect(geometry.mainWidth - 2 * geometry.paddingLeft).toBeLessThanOrEqual(1360 + 0.5);
      // Centered.
      expect(Math.abs(geometry.mainLeft - (geometry.vw - geometry.mainRight))).toBeLessThanOrEqual(1);
      expect(geometry.paddingLeft).toBe(width <= 480 ? 16 : 32);

      if (geometry.asideHasContent) {
        // 045 (M17): the title block measures 480 px, so a two-button aside wraps below it until 1024.
        if (width >= 1024) expect(geometry.asideBesideTitle, "aside on the right").toBe(true);
        if (width === 320) expect(geometry.asideBelowTitle, "aside stacked below").toBe(true);
      }
    });
  }
}

// 011 SC-001: switching the theme moves no element.
for (const width of [320, 1440]) {
  for (const path of SCREENS) {
    test(`${path} at ${width}px: identical element boxes in dark and light`, async ({ page, request }) => {
      test.skip(!(await isServed(request, path)), "screen not served yet");
      await page.setViewportSize({ width, height: 900 });
      if (isGated(path)) await signIn(page);
      await page.goto(path);
      await page.locator("h1").first().waitFor();
      // A web font that finishes loading between the two measures would move the text. Text drawn
      // later by JS (the diagram SVG) can ask for a face after fonts.ready has resolved, so every
      // declared face is loaded up front.
      await page.evaluate(() => Promise.all([...document.fonts].map((face) => face.load())).then(() => undefined));
      await page.evaluate(() => document.fonts.ready.then(() => undefined));

      const boxes = (theme: string) =>
        page.evaluate((t) => {
          document.documentElement.setAttribute("data-theme", t);
          // The progress bar canvas is transient navigation chrome, not page layout.
          return Array.from(document.body.querySelectorAll("*:not(canvas)")).map((el) => {
            const r = el.getBoundingClientRect();
            return [el.tagName, el.id, Math.round(r.x * 100) / 100, Math.round(r.y * 100) / 100, Math.round(r.width * 100) / 100, Math.round(r.height * 100) / 100];
          });
        }, theme);

      const dark = await boxes("dark");
      const light = await boxes("light");
      expect(light).toEqual(dark);
    });
  }
}

// 012 FR-026: the system states fit 320 and 1920 wide in pt-BR with no horizontal scroll.
for (const width of [320, 1920]) {
  test(`system states at ${width}px in pt-BR: no horizontal scroll`, async ({ page, context }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await createExercise(page, { name: "Escalas", duration: "15" });

    await openPlan(page);
    await page.locator("#create-plan").click();
    await expect(page.locator("#day-1")).toBeVisible();
    await page.locator("#day-3-select").click();
    await failNextChange(page);
    await addFromLibrary(page, "Escalas");
    await expectIndicator(page, "#plan-save-indicator", "not_saved");
    await expectLayoutSound(page);

    await context.setOffline(true);
    await expect(page.locator("#offline-banner")).toBeVisible();
    await expect(page.locator("#offline-pending")).toBeVisible();
    await expectLayoutSound(page);
    await context.setOffline(false);
  });
}
