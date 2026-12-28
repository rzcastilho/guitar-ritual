import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { openPlan, seedPlan } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";
import { deleteAllPlans, loadStarterPlans, publishPlan } from "../support/gallery";

// Accessibility of the gallery screens: list, plan, exercise, unavailable state and the Plan empty
// state that leads here (FR-024). Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

const VIEWPORTS = [320, 1920];

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

async function expectAccessible(page: Page) {
  await expectNoViolations(page);
  await expectTargetsLargeEnough(page);
}

for (const width of VIEWPORTS) {
  test(`axe and targets on the gallery screens at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);

    await openPlan(page);
    await expect(page.locator("#plan-empty")).toBeVisible();
    await expectAccessible(page);

    await page.goto("/gallery");
    await expect(page.locator("#gallery-plan-link-pentatonic-starter")).toBeVisible();
    await expectAccessible(page);

    await page.locator("#gallery-plan-link-pentatonic-starter").click();
    await expect(page.locator("#gallery-plan")).toBeVisible();
    await expectAccessible(page);

    await page.locator("#gallery-block-1-1-open").click();
    await expect(page.locator("#gallery-exercise-name")).toBeVisible();
    await expectAccessible(page);

    await page.goto("/gallery/plans/no-such-plan");
    await expect(page.locator("#gallery-unavailable")).toBeVisible();
    await expectAccessible(page);
  });
}

// 060 (FR-024, SC-009): the visitor list, with results and with none. The visits use their own
// address (`x-e2e-client-ip`) so the list's limit never counts the other specs' visits.
for (const width of VIEWPORTS) {
  test(`axe and targets on the visitor gallery list at ${width} px`, async ({ browser }) => {
    const context = await browser.newContext({ locale: "en-US", extraHTTPHeaders: { "x-e2e-client-ip": "203.0.113.65" } });
    const page = await context.newPage();
    await page.setViewportSize({ width, height: 900 });

    await page.goto("/gallery");
    await expect(page.locator("#gallery-plan-link-pentatonic-starter")).toBeVisible();
    await expect(page.locator("#visitor-start-free")).toBeVisible();
    await expectAccessible(page);

    await page.goto("/gallery?q=zzzz-no-such-plan");
    await expect(page.locator("#gallery-no-results")).toBeVisible();
    await expectAccessible(page);
    await context.close();
  });
}

test("the gallery is keyboard operable with a visible focus", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/gallery");
  await expect(page.locator("#gallery-plan-link-pentatonic-starter")).toBeVisible();

  const link = page.locator("#gallery-plan-link-pentatonic-starter");
  await link.focus();
  await expect(link).toBeFocused();
  const visible = await link.evaluate((el) => {
    const s = getComputedStyle(el);
    return (s.outlineStyle !== "none" && parseFloat(s.outlineWidth) > 0) || s.boxShadow !== "none";
  });
  expect(visible).toBe(true);

  await page.keyboard.press("Enter");
  await expect(page.locator("#gallery-plan")).toBeVisible();

  const open = page.locator("#gallery-block-1-1-open");
  await open.focus();
  await expect(open).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(page.locator("#gallery-exercise-name")).toBeVisible();

  const back = page.locator("#gallery-exercise-back");
  await back.focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#gallery-plan")).toBeVisible();
});

test("the gallery screens run without motion when reduced motion is requested", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await signInFresh(page);

  for (const path of ["/gallery", "/gallery/plans/pentatonic-starter", "/gallery/plans/no-such-plan"]) {
    await page.goto(path);
    await expect(page.locator("main")).toBeVisible();
    const slow = await page.evaluate(() => {
      const toMs = (v: string) => v.split(",").map((p) => (p.trim().endsWith("ms") ? parseFloat(p) : parseFloat(p) * 1000));
      return Array.from(document.querySelectorAll("*")).flatMap((e) => {
        const s = getComputedStyle(e);
        const longest = Math.max(...toMs(s.animationDuration), ...toMs(s.transitionDuration));
        return longest > 0.01 ? [`${e.tagName} ${longest}ms`] : [];
      });
    });
    expect(slow, path).toEqual([]);
  }
});

// 045 L19: the week scroller is a named group, so no two landmarks share a name.
test("landmark-unique passes on a gallery plan and on a publication", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/gallery/plans/pentatonic-starter");
  await expect(page.locator("#gallery-week-card")).toBeVisible();
  const plan = await new AxeBuilder({ page }).withRules(["landmark-unique"]).analyze();
  expect(plan.violations).toEqual([]);
  await expect(page.locator(".gallery-week-scroll")).toHaveAttribute("role", "group");

  const planId = await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }], { name: "Landmark plan" });
  await publishPlan(page, planId, { title: `Landmarks ${Date.now()}` });
  await page.locator("#plan-published-link").click();
  await expect(page.locator("#gallery-week-card")).toBeVisible();
  const publication = await new AxeBuilder({ page }).withRules(["landmark-unique"]).analyze();
  expect(publication.violations).toEqual([]);
});
