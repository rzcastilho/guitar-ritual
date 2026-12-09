import { test, expect } from "@playwright/test";
import { PRACTICE_WIDTHS, expectNoPageHScroll, practiceColumnRects } from "../support/layout";
import { TUESDAY_NOON, columns, openPractice, practiceItems, seedPlan, signInFresh, toolTab, transport } from "../support/practice";

// 016 US1: the timer card, prev/next and the single uppercase element.

test.use({ timezoneId: "America/Sao_Paulo" });

// These specs seed their own plan (a second seed over an existing plan is refused by the server).
const SEEDS_OWN_PLAN = /^US4-[25]:/;

test.beforeEach(async ({ page }, testInfo) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  if (SEEDS_OWN_PLAN.test(testInfo.title)) return;
  await seedPlan(page, [{ day: 2, count: 3, duration_minutes: 10 }]);
  await openPractice(page);
});

test("US1-1: the timer card shows overline, name, timer, transport and actions in order", async ({ page }) => {
  const card = page.locator("#practice-focus");
  await expect(card).toBeVisible();
  await expect(page.locator("#practice-overline")).toContainText("10 min");
  await expect(page.locator("#practice-focus-heading")).toBeVisible();
  await expect(page.locator("#practice-timer")).toHaveText("10:00");
  await expect(page.locator("#practice-timer")).toHaveAttribute("aria-live", "off");
  await expect(transport(page).locator("#practice-prev")).toBeVisible();
  await expect(transport(page).locator("#practice-start")).toBeVisible();
  await expect(transport(page).locator("#practice-next")).toBeVisible();
  await expect(page.locator("#practice-restart")).toBeVisible();
  await expect(page.locator("#practice-complete")).toBeVisible();

  const y = async (selector: string) => (await page.locator(selector).boundingBox())!.y;
  expect(await y("#practice-overline")).toBeLessThan(await y("#practice-focus-heading"));
  expect(await y("#practice-focus-heading")).toBeLessThan(await y("#practice-timer"));
  expect(await y("#practice-timer")).toBeLessThan(await y("#practice-start"));
  expect(await y("#practice-start")).toBeLessThan(await y("#practice-restart"));
});

test("US1-6: prev and next move one block, never wrap, and mark the ends aria-disabled", async ({ page }) => {
  const items = practiceItems(page);
  await expect(items.nth(0)).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#practice-prev")).toHaveAttribute("aria-disabled", "true");

  await page.locator("#practice-prev").click({ force: true });
  await expect(items.nth(0)).toHaveAttribute("aria-pressed", "true");

  await page.locator("#practice-next").click();
  await expect(items.nth(1)).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#practice-next")).toBeFocused();

  await page.locator("#practice-next").click();
  await expect(items.nth(2)).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#practice-next")).toHaveAttribute("aria-disabled", "true");
  await expect(page.locator("#practice-focus-heading")).toBeFocused();

  await page.locator("#practice-next").click({ force: true });
  await expect(items.nth(2)).toHaveAttribute("aria-pressed", "true");

  await page.locator("#practice-prev").click();
  await expect(items.nth(1)).toHaveAttribute("aria-pressed", "true");
});

test("US1-6: moving to a neighbor pauses the running timer and keeps its time", async ({ page }) => {
  await page.locator("#practice-start").click();
  await page.clock.runFor(60_000);
  await page.locator("#practice-next").click();
  await expect(page.locator("#practice-start")).toBeVisible();
  await page.locator("#practice-prev").click();
  await expect(page.locator("#practice-timer")).toHaveText("09:00");
});

test("US1-7: only the overline is uppercase inside the engine", async ({ page }) => {
  const uppercase = await page.locator("#practice-engine").evaluate((root) =>
    [root, ...Array.from(root.querySelectorAll("*"))]
      .filter((node) => getComputedStyle(node).textTransform === "uppercase")
      .map((node) => node.id),
  );
  expect(uppercase).toEqual(["practice-overline"]);
});

// 016 US2: the block list.

test("US2-1: items show number, name and 'category · duration · state'", async ({ page }) => {
  const items = practiceItems(page);
  await expect(items).toHaveCount(3);
  await expect(items.nth(0).locator(".practice-block-number")).toHaveText("1");
  await expect(items.nth(0).locator(".practice-block-meta")).toContainText("10 min · Em andamento");
  await expect(items.nth(1).locator(".practice-block-meta")).toContainText("Pendente");
  await expect(page.locator("#practice-progress")).toHaveAttribute("aria-valuetext", "0 de 30 min");
});

test("US2-3: focusing another block leaves every item's position and border unchanged", async ({ page }) => {
  const items = practiceItems(page);
  // The meta text (state word) and the "restantes" line change with the block's state and may wrap in the
  // narrow column; they are hidden so the measurement isolates the focus marking (border and background).
  await page.addStyleTag({ content: ".practice-remaining, .practice-block-meta { display: none !important; }" });
  const boxes = async () =>
    Promise.all(
      [0, 1, 2].map(async (i) => ({
        // relative to the list, so a page scroll caused by the click does not count
        box: await items.nth(i).evaluate((node) => {
          const rect = node.getBoundingClientRect();
          const list = node.closest("ol")!.getBoundingClientRect();
          return { x: rect.x, y: rect.y - list.y, width: rect.width, height: rect.height };
        }),
        border: await items.nth(i).evaluate((node) => getComputedStyle(node).borderTopWidth),
      })),
    );
  const before = await boxes();
  await items.nth(1).click();
  await expect(items.nth(1)).toHaveAttribute("aria-pressed", "true");
  expect(await boxes()).toEqual(before);
});

test("US4-1: a block without tools shows one sentence with a plan link, no tabs and no unbuilt tools", async ({ page }) => {
  await expect(page.locator("#practice-tools-none")).toBeVisible();
  await expect(page.locator("#practice-tools-plan-link")).toHaveAttribute("href", "/plan");
  await expect(page.locator("#practice-tool-tabs")).toHaveCount(0);
  await expect(page.locator("#practice-tools-list")).toHaveCount(0);
  await expect(page.locator("#practice-tools")).not.toContainText(/em breve/i);
});

test("US4-2: tool tabs have tab semantics and arrow, Home and End keys keep the single tab selected", async ({ page }) => {
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["metronome", "tuner"] }]);
  await openPractice(page);
  await expect(page.locator("#practice-tool-tabs")).toHaveAttribute("role", "tablist");
  const tab = toolTab(page, "metronome");
  await expect(page.locator("#practice-tool-tabs [role=tab]")).toHaveCount(1);
  await expect(tab).toHaveAttribute("aria-selected", "true");
  await expect(tab).toHaveAttribute("aria-controls", "practice-tool-panel-metronome");
  await expect(page.locator("#practice-tool-panel-metronome")).toHaveAttribute("role", "tabpanel");
  await tab.focus();
  for (const key of ["ArrowRight", "ArrowLeft", "Home", "End"]) {
    await page.keyboard.press(key);
    await expect(tab).toHaveAttribute("aria-selected", "true");
    await expect(tab).toBeFocused();
  }
});

test("US4-5: at 1440 the clip player sits in the middle column, the tools in their own column", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["metronome"] }]);
  await openPractice(page);
  const { main, tools } = columns(page);
  const mainBox = (await main.boundingBox())!;
  const toolsBox = (await tools.boundingBox())!;
  expect(toolsBox.x).toBeGreaterThanOrEqual(mainBox.x + mainBox.width - 1);
  await expect(tools.locator("#practice-material")).toHaveCount(0);
});

test("US6-1: at 1440 the three columns share a row, list about 260, tools about 340", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  const { list, main, tools } = await practiceColumnRects(page);
  expect(Math.abs(list.y - main.y)).toBeLessThanOrEqual(1);
  expect(Math.abs(tools.y - main.y)).toBeLessThanOrEqual(1);
  expect(list.width).toBeGreaterThanOrEqual(255);
  expect(list.width).toBeLessThanOrEqual(300);
  expect(tools.width).toBeGreaterThanOrEqual(335);
  expect(tools.width).toBeLessThanOrEqual(400);
  expect(main.width).toBeGreaterThan(list.width);
});

test("US6-2: at 320 the columns stack list, main, tools", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  const { list, main, tools } = await practiceColumnRects(page);
  expect(main.y).toBeGreaterThanOrEqual(list.y + list.height - 1);
  expect(tools.y).toBeGreaterThanOrEqual(main.y + main.height - 1);
});

for (const width of PRACTICE_WIDTHS) {
  test(`US6-3: no horizontal scroll at ${width}`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await expectNoPageHScroll(page);
  });
}
