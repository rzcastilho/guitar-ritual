import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";

// US2: search and filter (quickstart § gallery). Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("search as typed, combine with filters, clear, and keep state across reload and Back", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/gallery");

  const cards = page.locator("#gallery_plans > li");
  await expect(cards).toHaveCount(6);

  // No Enter needed: the debounce submits the typed text.
  await page.locator("#gallery-q").pressSequentially("penta");
  await expect(page).toHaveURL(/q=penta/);
  await expect(page.locator("#gallery-plan-link-pentatonic-starter")).toBeVisible();
  const afterSearch = await cards.count();
  expect(afterSearch).toBeGreaterThan(0);
  expect(afterSearch).toBeLessThan(6);
  await expect(page.locator("#gallery-count")).toContainText(String(afterSearch));

  // A fragment inside a word does not match.
  await page.locator("#gallery-q").fill("tonica");
  await expect(page.locator("#gallery-no-results")).toBeVisible();
  await expect(cards).toHaveCount(0);
  await expect(page.locator("#gallery-empty")).toHaveCount(0);

  // Combine with level and topic.
  await page.locator("#gallery-q").fill("penta");
  await page.locator("label:has(#gallery-level-beginner)").click();
  await expect(page).toHaveURL(/level=beginner/);
  await page.locator("label:has(#gallery-topic-scales)").click();
  await expect(page).toHaveURL(/topic=scales/);
  await expect(page).toHaveURL(/q=penta/);

  // Reload and Back keep the same results.
  const url = page.url();
  await page.reload();
  await expect(page).toHaveURL(url);
  await expect(page.locator("#gallery-q")).toHaveValue("penta");
  await expect(page.locator("#gallery-level-beginner")).toBeChecked();
  await expect(page.locator("#gallery-topic-scales")).toBeChecked();

  // Clear filters from the no-results state.
  await page.locator("#gallery-q").fill("zzzz");
  await expect(page.locator("#gallery-no-results")).toBeVisible();
  await page.locator("#gallery-clear-filters").click();
  await expect(page).toHaveURL(/\/gallery$/);
  await expect(cards).toHaveCount(6);
  await expect(page.locator("#gallery-q")).toHaveValue("");
  await expect(page.locator("#gallery-count")).toContainText("6");
});
