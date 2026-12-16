import { test, expect, type Page } from "@playwright/test";
import { fillExercise, openList, saveExercise, signInFresh } from "../support/exercises";
import { customizeTemplate, loadTemplates, template } from "../support/templates";
import { expectLayoutSound } from "../support/layout";
import { expectTargetsLargeEnough } from "../support/targets";

// #64: own exercises and team templates are grouped, tagged and filterable by origin
// (03-domain-components.md § 16).

async function setUp(page: Page, request: import("@playwright/test").APIRequestContext) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await loadTemplates(request, [
    template(`origin-a-${id}`, `Origem ${id} alfa`),
    template(`origin-b-${id}`, `Origem ${id} beta`, { category: "theory" }),
  ]);
  await signInFresh(page);
  await openList(page, `?q=${encodeURIComponent(`origem ${id}`)}`);
  await customizeTemplate(page, `${id} alfa`);
  await expect(page.locator(".phx-connected")).toBeVisible();
  await fillExercise(page, { name: `Origem ${id} minha` });
  await saveExercise(page);
  return id;
}

test("groups, tags and the own-version note", async ({ page, request }) => {
  const id = await setUp(page, request);
  await openList(page, `?q=${encodeURIComponent(`origem ${id}`)}`);

  const mine = page.locator("#exercises-mine");
  const templates = page.locator("#exercises-templates");
  await expect(mine.locator("h2")).toHaveText("Meus exercícios");
  await expect(templates.locator("h2")).toHaveText("Modelos da equipe");
  const [mineTop, templatesTop] = await Promise.all([
    mine.evaluate((el) => el.getBoundingClientRect().top),
    templates.evaluate((el) => el.getBoundingClientRect().top),
  ]);
  expect(mineTop).toBeLessThan(templatesTop);

  const own = mine.locator("li.exercise-row");
  await expect(own).toHaveCount(1);
  await expect(own.locator(".origin-tag")).toHaveText("Seu");
  await expect(own.locator(".exercise-row-meta")).toContainText("personalizado a partir de um modelo");

  const alfa = templates.locator("li.exercise-row", { hasText: `${id} alfa` });
  const beta = templates.locator("li.exercise-row", { hasText: `${id} beta` });
  await expect(alfa.locator(".origin-tag")).toHaveText("Modelo");
  await expect(alfa.locator(".origin-tag svg, .origin-tag .origin-tag-icon")).toHaveCount(1);
  await expect(alfa.locator(".exercise-row-meta")).toContainText("Equipe Fretmonk · você tem uma versão sua");
  await expect(beta.locator(".exercise-row-meta")).not.toContainText("versão sua");

  const background = (row: import("@playwright/test").Locator) => row.evaluate((el) => getComputedStyle(el).backgroundColor);
  expect(await background(own)).not.toBe(await background(alfa));

  await expect(page.locator("#exercises-count")).toContainText("3 exercícios: 1 seu, 2 modelos");
});

test("the origin filter is kept in the address, restored by Back to list and reset by Clear filters", async ({
  page,
  request,
}) => {
  const id = await setUp(page, request);
  await openList(page, `?q=${encodeURIComponent(`origem ${id}`)}`);

  await expect(page.locator("#origin-option-all .segmented-count")).toHaveText("3");
  await expect(page.locator("#origin-option-mine .segmented-count")).toHaveText("1");
  await expect(page.locator("#origin-option-templates .segmented-count")).toHaveText("2");

  await page.locator("#origin-option-mine").click();
  await expect(page).toHaveURL(/origin=mine/);
  await expect(page.locator("#origin-option-mine")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#exercises-templates")).toHaveCount(0);
  await expect(page.locator("#exercises-count")).toHaveText("1 exercício: 1 seu");

  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#origin-option-mine")).toHaveAttribute("aria-pressed", "true");

  await page.locator("#exercises a[id^=edit-]").first().click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/origin=mine/);
  await expect(page.locator("#exercises-templates")).toHaveCount(0);

  await page.locator("#origin-option-templates").click();
  await expect(page.locator("#exercises-mine")).toHaveCount(0);
  await page.locator("#category-chip-theory").click();
  await expect(page.locator("#exercises-templates li.exercise-row")).toHaveCount(1);
  await expect(page.locator("#origin-option-all .segmented-count")).toHaveText("1");

  await page.locator("#clear-filters").click();
  await expect(page).not.toHaveURL(/origin=|category=|q=/);
  await expect(page.locator("#origin-option-all")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#exercises-mine")).toBeVisible();
  await expect(page.locator("#exercises-templates")).toBeVisible();
});

test("rows align their columns, keep Delete outlined at rest and centre the category dot", async ({ page, request }) => {
  const id = await setUp(page, request);
  await page.setViewportSize({ width: 1440, height: 900 });
  await openList(page, `?q=${encodeURIComponent(`origem ${id}`)}`);

  const lefts = async (selector: string) =>
    page.locator(`#exercises li.exercise-row ${selector}`).evaluateAll((els) => els.map((el) => el.getBoundingClientRect().left));
  for (const column of [".exercise-row-col-defaults", ".exercise-row-col-material"]) {
    const values = await lefts(column);
    expect(values.length).toBe(3);
    for (const left of values) expect(Math.abs(left - values[0])).toBeLessThanOrEqual(1);
  }

  const del = page.locator("#exercises-mine button[id^=delete-]");
  const [border, color] = await del.evaluate((el) => [getComputedStyle(el).borderTopColor, getComputedStyle(el).color]);
  const edit = page.locator("#exercises-mine a[id^=edit-]");
  expect(border).toBe(await edit.evaluate((el) => getComputedStyle(el).borderTopColor));
  expect(color).toBe(await edit.evaluate((el) => getComputedStyle(el).color));

  const row = page.locator("#exercises-mine li.exercise-row").first();
  const dot = await row.locator(".exercise-row-dot").boundingBox();
  const name = await row.locator(".exercise-row-name").boundingBox();
  expect(dot && name).toBeTruthy();
  // The dot sits before the name, on the name's first line (045, L14).
  const dotCentre = dot!.y + dot!.height / 2;
  const nameCentre = name!.y + name!.height / 2;
  expect(Math.abs(dotCentre - nameCentre)).toBeLessThanOrEqual(2);
  expect(dot!.x + dot!.width).toBeLessThanOrEqual(name!.x);

  const gap = await page.locator("#new-exercise").evaluate((el) => getComputedStyle(el).columnGap);
  expect(gap).toBe("6px");

  for (const width of [320, 375, 1440]) {
    await page.setViewportSize({ width, height: 900 });
    await openList(page, `?q=${encodeURIComponent(`origem ${id}`)}`);
    await expectLayoutSound(page);
    await expectTargetsLargeEnough(page);
  }
});
