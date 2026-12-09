import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { expectTargetsLargeEnough } from "../support/targets";
import { addFromLibrary, createExercise, openPlan, openPlanBoard, seedPlan, signInFresh, stepper } from "../support/plans";

// Accessibility of the Plan screen (ui-plan-screen.md § 7, FR-015, SC-006).

const VIEWPORTS = [
  { name: "320 px", width: 320, height: 800 },
  { name: "1280 px", width: 1280, height: 900 },
  { name: "1440 px", width: 1440, height: 900 },
];
const SCHEMES = ["dark", "light"] as const;

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

for (const viewport of VIEWPORTS) {
  test.describe(`axe at ${viewport.name}`, () => {
    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width: viewport.width, height: viewport.height });
      await signInFresh(page);
    });

    test("empty state and empty library", async ({ page }) => {
      await openPlan(page);
      await expect(page.locator("#plan-empty")).toBeVisible();
      await expectNoViolations(page);

      await page.locator("#create-plan").click();
      await expect(page.locator("#day-1")).toBeVisible();
      await expect(page.locator("#library-empty")).toBeVisible();
      await expectNoViolations(page);
    });

    test("populated week, block selected and unavailable moves", async ({ page }) => {
      await seedPlan(page, [
        { day: 1, count: 2, duration_minutes: 15 },
        { day: 3, count: 1, duration_minutes: 30 },
      ]);
      await openPlanBoard(page);
      await expect(page.locator("#day-1 .plan-block")).toHaveCount(2);
      await expectNoViolations(page);

      await page.locator("#day-1 .plan-block button").first().click();
      await expect(page.locator("#block-duration")).toBeVisible();
      await expectNoViolations(page);

      // The first block of Monday cannot move up or to a previous day.
      await expect(page.locator("#block-move-up")).toHaveAttribute("aria-disabled", "true");
      await expect(page.locator("#block-move-prev-day")).toHaveAttribute("aria-disabled", "true");
      await expectNoViolations(page);
    });

    test("over-limit day", async ({ page }) => {
      await seedPlan(page, [{ day: 2, count: 25, duration_minutes: 10 }]);
      await openPlanBoard(page);
      await expect(page.locator("#day-2-total")).toHaveAttribute("data-over-limit", "true");
      await expectNoViolations(page);
    });

    test("unsaved state and leave dialog", async ({ page, context }) => {
      await createExercise(page, { name: "Escalas", duration: "15" });
      await openPlan(page);
      await page.locator("#create-plan").click();
      await expect(page.locator("#day-1")).toBeVisible();

      await context.setOffline(true);
      await addFromLibrary(page, "Escalas");
      await expect(page.locator("#plan-board [data-pending='true']").first()).toBeVisible();
      await expectNoViolations(page);

      await page.locator("#practice-today").click();
      await expect(page.locator("#plan-leave-dialog")).toBeVisible();
      await expectNoViolations(page);
      await page.locator("#plan-leave-stay").click();
      await context.setOffline(false);
    });

    test("library with no match", async ({ page }) => {
      await createExercise(page, { name: "Escalas", duration: "15" });
      await openPlan(page);
      await page.locator("#create-plan").click();
      await expect(page.locator("#day-1")).toBeVisible();

      await page.locator("#library-q").fill("zzzz");
      await expect(page.locator("#library-no-results")).toBeVisible();
      await expectNoViolations(page);
    });
  });
}

test("keyboard only: a plan is created and a block added, adjusted and moved", async ({ page }) => {
  // A fixed clock makes today Tuesday, so the block lands on day 2 and can move on to day 3.
  await page.clock.install({ time: new Date("2026-12-08T12:00:00Z") });
  await signInFresh(page);
  await createExercise(page, { name: "Escalas", duration: "15" });
  await openPlan(page);

  await page.locator("#create-plan").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#day-1")).toBeVisible();

  await page.locator("#library-items button", { hasText: "Escalas" }).first().focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#plan-board .plan-block")).toHaveCount(1);

  await page.locator("#plan-board .plan-block button").first().focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#block-duration")).toBeVisible();

  await page.locator("#block-duration-stepper-increase").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#block-duration")).toHaveValue("20");
  await page.locator("#block-notes").focus();
  await page.keyboard.type("Devagar");
  await page.keyboard.press("Tab");

  await page.locator("#block-move-next-day").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#day-3 .plan-block")).toHaveCount(1);
  await expect(page.locator("#day-2 .plan-block")).toHaveCount(0);
});

test("Tab order: header, library, week, block panel", async ({ page }) => {
  await signInFresh(page);
  await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 15 }]);
  await openPlanBoard(page);
  await page.locator("#day-1 .plan-block button").first().click();
  await expect(page.locator("#block-duration")).toBeVisible();

  const order = await page.evaluate(() => {
    const position = (selector: string) => {
      const el = document.querySelector(selector);
      if (!el) return -1;
      const all = Array.from(document.querySelectorAll<HTMLElement>("a[href],button,input,select,textarea,[tabindex]")).filter(
        (e) => e.tabIndex >= 0 && !(e as HTMLButtonElement).disabled,
      );
      return all.findIndex((e) => e === el || el.contains(e));
    };
    return [position("#practice-today"), position("#library-q"), position("#day-1-select"), position("#block-duration")];
  });
  expect(order.every((index) => index >= 0)).toBe(true);
  expect([...order].sort((a, b) => a - b)).toEqual(order);
});

test("reduced motion disables transitions on the populated plan", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await signInFresh(page);
  await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 15 }]);
  await openPlanBoard(page);
  await page.locator("#day-1 .plan-block button").first().click();
  await expect(page.locator("#block-duration")).toBeVisible();

  const slow = await page.evaluate(() => {
    const toMs = (v: string) => v.split(",").map((p) => (p.trim().endsWith("ms") ? parseFloat(p) : parseFloat(p) * 1000));
    return Array.from(document.querySelectorAll("#plan-board *, #plan-library *")).flatMap((e) => {
      const s = getComputedStyle(e);
      const longest = Math.max(...toMs(s.animationDuration), ...toMs(s.transitionDuration));
      return longest > 0.01 ? [`${e.tagName} ${longest}ms`] : [];
    });
  });
  expect(slow).toEqual([]);
});

for (const scheme of SCHEMES) {
  for (const width of [320, 1440]) {
    test(`axe with the block editor open, ${scheme} theme at ${width} px`, async ({ page }) => {
      await page.emulateMedia({ colorScheme: scheme });
      await page.setViewportSize({ width, height: 900 });
      await signInFresh(page);
      await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 15 }]);
      await openPlanBoard(page);
      await page.locator("#day-1 .plan-block button").first().click();
      await expect(page.locator("#block-duration")).toBeVisible();
      await expectNoViolations(page);

      // A stepper at its limit and the empty prompt are covered too.
      await stepper(page, "duration", "decrease");
      await stepper(page, "duration", "decrease");
      await expect(page.locator("#block-duration-stepper-decrease")).toBeDisabled();
      await expectNoViolations(page);
      await page.locator("#block-remove").click();
      await expect(page.locator("#block-panel-empty")).toBeVisible();
      await expectNoViolations(page);
    });
  }
}

// contracts/ui-plan-screen.md § 6, automated.

async function openPopulatedPlan(page: Page) {
  await seedPlan(page, [
    { day: 1, count: 2, duration_minutes: 15 },
    { day: 3, count: 1, duration_minutes: 30 },
  ]);
  await openPlanBoard(page);
  await page.locator("#day-1 .plan-block button").first().click();
  await expect(page.locator("#block-duration")).toBeVisible();
}

const CONTROLS = "a[href], button, input, select, textarea, [tabindex]:not([tabindex='-1']), #plan-week-card";

for (const width of [320, 1440]) {
  test.describe(`§ 6 checks at ${width} px`, () => {
    test.beforeEach(async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await signInFresh(page);
      await createExercise(page, { name: "Escalas", duration: "15" });
      await openPopulatedPlan(page);
    });

    test("every button, textarea and scroll region has an accessible name", async ({ page }) => {
      const unnamed = await page.evaluate(() => {
        const nameOf = (e: Element) => {
          const byId = (e.getAttribute("aria-labelledby") ?? "")
            .split(/\s+/)
            .map((id) => document.getElementById(id)?.textContent ?? "")
            .join(" ");
          const labels = Array.from((e as HTMLTextAreaElement).labels ?? []).map((l) => l.textContent).join(" ");
          return `${e.getAttribute("aria-label") ?? ""} ${byId} ${labels} ${e.textContent ?? ""}`.trim();
        };
        const scrollers = Array.from(document.querySelectorAll("#plan-board *, #plan-week-card")).filter(
          (e) => e.scrollWidth > e.clientWidth && getComputedStyle(e).overflowX !== "visible",
        );
        const all = [...Array.from(document.querySelectorAll("button, textarea")), ...scrollers];
        return all.filter((e) => nameOf(e) === "").map((e) => e.outerHTML.slice(0, 80));
      });
      expect(unnamed).toEqual([]);

      await expect(page.locator("#block-duration-stepper-decrease")).toHaveAttribute("aria-label", /\S/);
      await expect(page.locator("#block-duration-stepper-increase")).toHaveAttribute("aria-label", /\S/);
      await expect(page.locator("#library-items button").first()).toHaveAttribute("aria-label", /\S+/);
    });

    test("every interactive box is at least 44 x 44", async ({ page }) => {
      await expectTargetsLargeEnough(page);
    });

    test("every control shows a focus indicator after keyboard focus", async ({ page }) => {
      const handles = await page.locator(CONTROLS).elementHandles();
      const missing: string[] = [];
      for (const handle of handles) {
        if (!(await handle.isVisible())) continue;
        await handle.scrollIntoViewIfNeeded();
        await handle.focus();
        await page.keyboard.press("Shift+Tab");
        await page.keyboard.press("Tab");
        const shown = await handle.evaluate((e) => {
          const s = getComputedStyle(e);
          const outline = s.outlineStyle !== "none" && parseFloat(s.outlineWidth) > 0;
          return outline || s.boxShadow !== "none";
        });
        if (!shown) missing.push(await handle.evaluate((e) => e.outerHTML.slice(0, 80)));
      }
      expect(missing).toEqual([]);
    });
  });
}

for (const width of [320, 375, 768, 1024, 1440, 1920]) {
  test(`no page-level horizontal scroll at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await openPopulatedPlan(page);
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    expect(overflow).toBeLessThanOrEqual(0);
  });
}

test("reduced motion: day headers, blocks and steppers have no transition", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await signInFresh(page);
  await openPopulatedPlan(page);
  const durations = await page.evaluate(() =>
    Array.from(document.querySelectorAll("#day-1-select, #day-1 .plan-block button, #block-duration-stepper-increase")).map(
      (e) => getComputedStyle(e).transitionDuration,
    ),
  );
  expect(durations.length).toBeGreaterThanOrEqual(3);
  for (const d of durations) expect(d.split(",").every((p) => parseFloat(p) === 0)).toBe(true);
});
