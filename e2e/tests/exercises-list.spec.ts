import { test, expect } from "@playwright/test";
import { createExercise, openList, signInFresh } from "../support/exercises";
import { expectLayoutSound } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// US2: browse, search and filter (quickstart § 4).

async function names(page: import("@playwright/test").Page) {
  return (await page.locator("#exercises .exercise-row-name").allTextContents()).map((text) => text.trim());
}

test("filtering 11 exercises to 3 and clearing", async ({ page }) => {
  await signInFresh(page);
  for (let n = 1; n <= 8; n++) await createExercise(page, { name: `Picking ${n}`, category: "technique" });
  for (let n = 1; n <= 3; n++) await createExercise(page, { name: `Scale ${n}`, category: "theory" });

  await openList(page);
  await expect(page.locator("#exercises-count")).toContainText("11 de 11");

  await page.locator("#category-chip-theory").click();
  await expect(page.locator("#category-chip-theory")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#exercises-count")).toContainText("3 de 11");
  await expect(page).toHaveURL(/category=theory/);
  await expect(page.locator("#exercises li")).toHaveCount(3);

  await page.locator("#category-chip-all").click();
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
  await expect(page.locator("#no-results-new-exercise")).toHaveCount(0);
  await expect(page.locator("main .primary-button")).toHaveCount(1);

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

  await page.locator("#exercises a[id^=edit-]").first().click();
  await expect(page.locator("#exercise-form")).toBeVisible();

  // Back to list link
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/q=scale/);
  await expect(page).toHaveURL(/category=theory/);
  await expect(page.locator("#exercise-search")).toHaveValue("scale");
  await expect(page.locator("#category-chip-theory")).toHaveAttribute("aria-pressed", "true");

  // Browser back: filter changes replace history, so one step returns to the editor's origin.
  await page.locator("#exercises a[id^=edit-]").first().click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await page.goBack();
  await expect(page.locator("#exercise-search")).toHaveValue("scale");
  await expect(page.locator("#category-chip-theory")).toHaveAttribute("aria-pressed", "true");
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

test("rows, chips and states fit at every width with 44-pt targets", async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "A very long exercise name that must wrap inside its column without sideways scroll" });
  await createExercise(page, { name: "Scale", category: "theory" });

  for (const width of [320, 390, 1440, 1920]) {
    await page.setViewportSize({ width, height: 900 });
    await openList(page);
    await expectLayoutSound(page);
    await expectTargetsLargeEnough(page);
    await expect(page.locator("main .primary-button")).toHaveCount(1);
  }

  await page.setViewportSize({ width: 390, height: 900 });
  await openList(page);
  const tops = await page
    .locator("#exercises li")
    .first()
    .locator(".exercise-row-col")
    .evaluateAll((cols) => cols.map((col) => col.getBoundingClientRect().top));
  // Identity, defaults and material stack; the actions wrap below identity (beside material when
  // they are narrow enough to share its line).
  expect(tops[1]).toBeGreaterThan(tops[0]);
  expect(tops[2]).toBeGreaterThan(tops[1]);
  expect(tops[3]).toBeGreaterThan(tops[1]);
});
