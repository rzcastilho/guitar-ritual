import { test, expect } from "@playwright/test";
import { PRACTICE_WIDTHS, expectNoPageHScroll, practiceColumnRects } from "../support/layout";
import { installFakePlayer } from "../support/clip_player";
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

test("header meta line: weekday, blocks, total and the edit-plan link, then the progress", async ({ page }) => {
  const meta = page.locator("p#practice-meta");
  await expect(meta).toBeVisible();
  await expect(meta.locator("span#practice-day")).toHaveText("Terça-feira");
  await expect(meta.locator("span#practice-block-count")).toContainText("3");
  await expect(meta.locator("span#practice-total")).toContainText("30");
  await expect(meta.locator("a#practice-edit-plan")).toHaveAttribute("href", "/plan");
  await expect(meta.locator("a#practice-edit-plan")).toHaveText("Editar plano");
  const order = await meta.evaluate((node) => Array.from(node.children).map((child) => child.id));
  expect(order).toEqual(["practice-day", "practice-block-count", "practice-total", "practice-edit-plan"]);
  const metaBox = (await meta.boundingBox())!;
  const progressBox = (await page.locator(".practice-progress").first().boundingBox())!;
  // The compact progress follows the meta line: at its inline end on the same row, or below it when wrapped.
  expect(progressBox.x >= metaBox.x + metaBox.width - 1 || progressBox.y >= metaBox.y + metaBox.height - 1).toBe(true);
});

test("transport buttons carry aria-hidden Heroicons and the primary one is hero-sized", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  for (const [id, icon] of [["practice-prev", "hero-backward"], ["practice-next", "hero-forward"], ["practice-start", "hero-play"]]) {
    await expect(page.locator(`#${id} span.${icon}[aria-hidden]`)).toHaveCount(1);
  }
  expect((await page.locator("#practice-start").boundingBox())!.height).toBeGreaterThanOrEqual(56);
  await page.locator("#practice-start").click();
  await expect(page.locator("#practice-pause span.hero-pause[aria-hidden]")).toHaveCount(1);
  expect((await page.locator("#practice-pause").boundingBox())!.height).toBeGreaterThanOrEqual(56);
});

test("the clip speed control exposes aria-pressed on every option", async ({ page }) => {
  await installFakePlayer(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: [{ video_id: "dQw4w9WgXcQ", start: 0, end: 30, name: "Demo", loop: false }] }]);
  await openPractice(page);
  await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");
  const options = page.locator("#practice-player-speeds button");
  await expect(options.first()).toBeVisible();
  const count = await options.count();
  expect(count).toBeGreaterThan(1);
  for (let i = 0; i < count; i++) {
    await expect(options.nth(i)).toHaveAttribute("aria-pressed", /^(true|false)$/);
  }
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
  // The selected block is in progress, only the one after it is next (#52).
  await expect(items.nth(0).locator(".practice-block-meta")).toContainText("10 min · Em andamento");
  await expect(items.nth(1).locator(".practice-block-meta")).toContainText("Próximo");
  await expect(items.nth(2).locator(".practice-block-meta")).toContainText("Pendente");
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

// #52: the tools sit under the timer in the main column, which takes all the width to the right.
test("US4-5: at 1440 the tools card sits under the timer, in the main column, apart from the material", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["metronome"] }]);
  await openPractice(page);
  const { main, tools } = columns(page);
  const mainBox = (await main.boundingBox())!;
  const toolsBox = (await tools.boundingBox())!;
  const timerBox = (await page.locator("#practice-focus").boundingBox())!;
  expect(toolsBox.y).toBeGreaterThanOrEqual(timerBox.y + timerBox.height - 1);
  expect(Math.abs(toolsBox.x - mainBox.x)).toBeLessThanOrEqual(1);
  expect(Math.abs(toolsBox.width - mainBox.width)).toBeLessThanOrEqual(1);
  await expect(tools.locator("#practice-material")).toHaveCount(0);
});

test("US6-1: at 1440 the list and the main column share a row, list about 260, main the rest", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  const { list, main, tools } = await practiceColumnRects(page);
  expect(Math.abs(list.y - main.y)).toBeLessThanOrEqual(1);
  expect(list.width).toBeGreaterThanOrEqual(255);
  expect(list.width).toBeLessThanOrEqual(300);
  expect(main.width).toBeGreaterThan(list.width * 3);
  expect(tools.y).toBeGreaterThan(main.y);
});

test("US6-2: at 320 the list comes first, then the main column with the tools under the timer", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  const { list, main, tools } = await practiceColumnRects(page);
  expect(main.y).toBeGreaterThanOrEqual(list.y + list.height - 1);
  const timer = (await page.locator("#practice-focus").boundingBox())!;
  expect(tools.y).toBeGreaterThanOrEqual(timer.y + timer.height - 1);
  expect(tools.y + tools.height).toBeLessThanOrEqual(main.y + main.height + 1);
});

for (const width of PRACTICE_WIDTHS) {
  test(`US6-3: no horizontal scroll at ${width}`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await expectNoPageHScroll(page);
  });
}
