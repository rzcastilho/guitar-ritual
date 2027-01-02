import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// US3: read a plan in full, read-only (quickstart § gallery). Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

const EDIT_CONTROLS = "form, button, input, textarea, select, [contenteditable], [phx-click], [phx-submit]";

test("a plan shows the whole week in order with totals, and its exercises open read-only", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/gallery");

  // Filter first so Back to gallery has something to restore.
  await page.locator("#gallery-q").pressSequentially("penta");
  await expect(page).toHaveURL(/q=penta/);
  await page.locator("#gallery-plan-link-pentatonic-starter").click();
  await expect(page).toHaveURL(/\/gallery\/plans\/pentatonic-starter\?q=penta/);

  await expect(page.locator("#gallery-plan-title")).toHaveText("Pentatônica para iniciantes");
  await expect(page.locator("nav a[href='/gallery']")).toHaveAttribute("aria-current", "page");

  // Monday to Sunday, in order.
  const days = page.locator("#gallery-week > li");
  await expect(days).toHaveCount(7);
  const headings = await page.locator("#gallery-week > li > h3 .plan-day-name").allTextContents();
  expect(headings.map((h) => h.trim())).toEqual([
    "Segunda",
    "Terça",
    "Quarta",
    "Quinta",
    "Sexta",
    "Sábado",
    "Domingo",
  ]);

  // Study days carry a total; rest days say so.
  await expect(page.locator("#gallery-day-1-total")).toHaveText("20 min");
  await expect(page.locator("#gallery-day-3-rest")).toBeVisible();
  await expect(page.locator("#gallery-day-3-total")).toHaveText("Livre");
  for (const day of [3, 6, 7]) await expect(page.locator(`#gallery-day-${day}-rest`)).toBeVisible();
  await expect(page.locator("#gallery-day-1 li.plan-block")).toHaveCount(2);

  await expect(page.locator("#gallery-plan-totals")).toContainText("4 dias · 1h 20 por semana");

  // No editing controls anywhere on the plan (the filter form is not part of this screen): the
  // only controls are Copy, which makes the user's own copy, and Share (061: its button and the
  // read-only address field); both leave this plan untouched.
  const controls = page.locator("#gallery-plan").locator(EDIT_CONTROLS);
  await expect(controls).toHaveCount(3);
  expect(await controls.evaluateAll((nodes) => nodes.map((n) => n.id))).toEqual(["gallery-copy", "plan-share-button", "plan-share-url"]);
  await expect(page.locator("#plan-share-url")).toHaveAttribute("readonly", "");

  // Open an exercise.
  await page.locator("#gallery-block-1-1-open").click();
  await expect(page).toHaveURL(/\/gallery\/plans\/pentatonic-starter\/exercises\/chromatic-1-2-3-4\?q=penta/);
  await expect(page.locator("#gallery-exercise-name")).toBeVisible();
  await expect(page.locator("#gallery-exercise-material")).toHaveText("tablatura");
  await expect(page.locator("#gallery-exercise-instructions")).toBeVisible();
  await expect(page.locator("#template-customize")).toHaveCount(0);
  await expect(page.locator("#gallery-exercise").locator(EDIT_CONTROLS)).toHaveCount(0);
  await expect(page.locator("#gallery-exercise iframe, #gallery-exercise audio, #gallery-exercise video")).toHaveCount(0);

  // Back to the plan, then back to the gallery with the search restored.
  await page.locator("#gallery-exercise-back").click();
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await page.locator("#gallery-back").click();
  await expect(page).toHaveURL(/\/gallery\?q=penta/);
  await expect(page.locator("#gallery-q")).toHaveValue("penta");
  await expect(page.locator("#gallery-plan-link-pentatonic-starter")).toBeVisible();
});

test("stale addresses show the unavailable state with a way back", async ({ page }) => {
  await signInFresh(page);

  for (const path of [
    "/gallery/plans/no-such-plan?level=beginner",
    "/gallery/plans/pentatonic-starter/exercises/not-in-this-plan?level=beginner",
  ]) {
    await page.goto(path);
    await expect(page.locator("#gallery-unavailable")).toBeVisible();
    await expect(page.locator("#gallery-plan")).toHaveCount(0);
    await page.locator("#gallery-unavailable-back").click();
    await expect(page).toHaveURL(/\/gallery\?level=beginner/);
    await expect(page.locator("#gallery-heading")).toBeVisible();
  }
});
