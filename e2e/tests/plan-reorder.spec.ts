import { test, expect, type Page } from "@playwright/test";
import { addFromLibrary, createExercise, openPlan, signInFresh } from "../support/plans";

// US3: reorder, move, duplicate and remove blocks (quickstart § 4).

const NAMES = ["Escalas", "Arpejos", "Acordes"];

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  for (const name of NAMES) await createExercise(page, { name, duration: "15" });
  await openPlan(page);
  await page.locator("#create-plan").click();
  await expect(page.locator("#day-1")).toBeVisible();
  await page.locator("#day-3-select").click();
  for (const name of NAMES) await addFromLibrary(page, name);
  await expect(page.locator("#day-3 .plan-block")).toHaveCount(3);
  await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);
});

const names = (page: Page, day: number) => page.locator(`#day-${day} .plan-block-name`);
const savedAll = (page: Page) => expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);

async function select(page: Page, name: string) {
  await page.locator("#day-3 .plan-block button", { hasText: name }).click();
}

test("up and down reorder the day and persist", async ({ page }) => {
  await select(page, "Arpejos");
  await page.locator("#block-move-up").click();
  await expect(names(page, 3)).toHaveText(["Arpejos", "Escalas", "Acordes"]);
  await expect(page.locator("#block-move-up")).toHaveAttribute("aria-disabled", "true");
  await page.locator("#block-move-down").click();
  await page.locator("#block-move-down").click();
  await expect(names(page, 3)).toHaveText(["Escalas", "Acordes", "Arpejos"]);
  await savedAll(page);

  await page.reload();
  await expect(names(page, 3)).toHaveText(["Escalas", "Acordes", "Arpejos"]);
});

test("previous and next day move the block to the end of the adjacent day", async ({ page }) => {
  await select(page, "Escalas");
  await page.locator("#block-move-next-day").click();
  await expect(names(page, 3)).toHaveText(["Arpejos", "Acordes"]);
  await expect(names(page, 4)).toHaveText(["Escalas"]);
  await expect(page.locator("#day-4")).toHaveAttribute("data-selected", "true");
  await expect(page.locator("#block-context")).toContainText("Quinta");
  await page.locator("#block-move-prev-day").click();
  await expect(names(page, 3)).toHaveText(["Arpejos", "Acordes", "Escalas"]);
  await savedAll(page);
});

test("duplicate adds a copy below and selects it", async ({ page }) => {
  await select(page, "Escalas");
  await page.locator("#block-duration").fill("30");
  await page.locator("#block-duration").blur();
  await page.locator("#block-more").click();
  await page.locator("#block-duplicate").click();

  await expect(names(page, 3)).toHaveText(["Escalas", "Escalas", "Arpejos", "Acordes"]);
  await expect(page.locator("#day-3 .plan-block button").nth(1)).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#block-duration")).toHaveValue("30");
  await savedAll(page);
  await page.reload();
  await expect(names(page, 3)).toHaveText(["Escalas", "Escalas", "Arpejos", "Acordes"]);
});

test("remove is immediate and moves focus to the day", async ({ page }) => {
  await select(page, "Arpejos");
  await page.locator("#block-remove").click();

  await expect(names(page, 3)).toHaveText(["Escalas", "Acordes"]);
  await expect(page.locator("#block-panel-empty")).toBeVisible();
  await expect(page.locator("#day-3-select")).toBeFocused();
  await savedAll(page);
  await page.reload();
  await expect(names(page, 3)).toHaveText(["Escalas", "Acordes"]);
});

test("unavailable buttons are disabled for assistive technology and explain why", async ({ page }) => {
  await select(page, "Escalas");
  await expect(page.locator("#block-move-up")).toHaveAttribute("aria-disabled", "true");
  await expect(page.locator("#block-move-up-reason")).toContainText("primeiro");
  // Playwright treats aria-disabled as not actionable; a user can still press it.
  await page.locator("#block-move-up").click({ force: true });
  await expect(names(page, 3)).toHaveText(["Escalas", "Arpejos", "Acordes"]);
  await expect(page.locator("#plan-alert")).toContainText("primeiro");

  await page.locator("#day-1-select").click();
  await addFromLibrary(page, "Escalas");
  await expect(page.locator("#block-move-prev-day")).toHaveAttribute("aria-disabled", "true");
  await expect(page.locator("#block-move-prev-day-reason")).toContainText("Segunda");
});
