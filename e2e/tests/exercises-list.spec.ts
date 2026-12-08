import { test, expect } from "@playwright/test";
import { createExercise, openList, signInFresh } from "../support/exercises";

// US2: browse, search and filter (quickstart § 4).

async function names(page: import("@playwright/test").Page) {
  return page.locator("#exercises .exercise-name").allTextContents();
}

test("filtering 11 exercises to 3 and clearing", async ({ page }) => {
  await signInFresh(page);
  for (let n = 1; n <= 8; n++) await createExercise(page, { name: `Picking ${n}`, category: "technique" });
  for (let n = 1; n <= 3; n++) await createExercise(page, { name: `Scale ${n}`, category: "theory" });

  await openList(page);
  await expect(page.locator("#exercises-count")).toContainText("11 de 11");

  await page.locator("#exercise-category-filter").selectOption("theory");
  await expect(page.locator("#exercises-count")).toContainText("3 de 11");
  await expect(page).toHaveURL(/category=theory/);
  await expect(page.locator("#exercises li")).toHaveCount(3);

  await page.locator("#exercise-category-filter").selectOption("");
  await expect(page.locator("#exercises-count")).toContainText("11 de 11");
  await expect(page).not.toHaveURL(/category=/);
});

test("nothing found offers to clear and to create", async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Spider walk" });
  await openList(page);

  await page.locator("#exercise-search").fill("zzzz");
  await expect(page.locator("#exercises-no-results")).toBeVisible();
  await expect(page.locator("#exercises-count")).toContainText("0 de 1");
  await expect(page.locator("#no-results-new-exercise")).toBeVisible();

  await page.locator("#clear-filters").click();
  await expect(page.locator("#exercises-no-results")).toHaveCount(0);
  await expect(page.locator("#exercise-search")).toHaveValue("");
  await expect(page.locator("#exercises li")).toHaveCount(1);
});

test("an empty library offers to create the first exercise", async ({ page }) => {
  await signInFresh(page);
  await openList(page);
  await expect(page.locator("#exercises-empty")).toBeVisible();
  await expect(page.locator("#exercises-count")).toHaveCount(0);
  await page.locator("#empty-new-exercise").click();
  await expect(page).toHaveURL(/\/exercises\/new/);
});

test("exercises are ordered by name ignoring case", async ({ page }) => {
  await signInFresh(page);
  for (const name of ["b", "A", "c"]) await createExercise(page, { name });
  await openList(page);
  expect(await names(page)).toEqual(["A", "b", "c"]);
});

test("search and category survive opening an exercise and returning", async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Scale one", category: "theory" });
  await createExercise(page, { name: "Scale two", category: "theory" });
  await createExercise(page, { name: "Picking", category: "technique" });

  await openList(page, "?q=scale&category=theory");
  await expect(page.locator("#exercises-count")).toContainText("2 de 3");

  await page.locator("#exercises a.exercise-link").first().click();
  await expect(page.locator("#exercise-form")).toBeVisible();

  // Back to list link
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/q=scale/);
  await expect(page).toHaveURL(/category=theory/);
  await expect(page.locator("#exercise-search")).toHaveValue("scale");
  await expect(page.locator("#exercise-category-filter")).toHaveValue("theory");

  // Browser back: filter changes replace history, so one step returns to the editor's origin.
  await page.locator("#exercises a.exercise-link").first().click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await page.goBack();
  await expect(page.locator("#exercise-search")).toHaveValue("scale");
  await expect(page.locator("#exercise-category-filter")).toHaveValue("theory");
  await expect(page.locator("#exercises-count")).toContainText("2 de 3");
});

test("two browser contexts see only their own exercises", async ({ browser }) => {
  const contexts = [await browser.newContext(), await browser.newContext()];
  const pages = await Promise.all(contexts.map((context) => context.newPage()));

  for (const [index, page] of pages.entries()) {
    await signInFresh(page);
    await createExercise(page, { name: `Only user ${index}` });
  }
  for (const [index, page] of pages.entries()) {
    await openList(page);
    expect(await names(page)).toEqual([`Only user ${index}`]);
    await expect(page.locator("#exercises-count")).toContainText("1 de 1");
  }
  await Promise.all(contexts.map((context) => context.close()));
});
