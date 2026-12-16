import { test, expect } from "@playwright/test";
import { addFromLibrary, createExercise, openPlan, signInFresh } from "../support/plans";

// US2: adjust a block, its notes and tools (quickstart § 3).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Escalas maiores", duration: "15" });
  await openPlan(page);
  await page.locator("#create-plan").click();
  await expect(page.locator("#day-1")).toBeVisible();
  await page.locator("#day-3-select").click();
});

async function savedAll(page: import("@playwright/test").Page) {
  await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);
}

test("edit duration, tempos, notes and the metronome, and they persist", async ({ page }) => {
  await addFromLibrary(page, "Escalas maiores");
  await expect(page.locator("#block-panel-empty")).toHaveCount(0);
  await expect(page.locator("#block-rule")).toBeVisible();

  await page.locator("#block-duration").fill("45");
  await page.locator("#block-duration").blur();
  await page.locator("#block-start-bpm").fill("80");
  await page.locator("#block-start-bpm").blur();
  await page.locator("#block-target-bpm").fill("140");
  await page.locator("#block-target-bpm").blur();
  await page.locator("#block-notes").fill("Cuidado com a mão direita");
  await expect(page.locator("#block-notes-count")).toContainText("25");
  await page.locator("#block-metronome").click();
  await expect(page.locator("#block-metronome")).toHaveAttribute("aria-pressed", "true");
  await page.locator("#block-notes").blur();

  await expect(page.locator("#day-3-total")).toContainText("45 min");
  await savedAll(page);

  await page.reload();
  await expect(page.locator("#day-3-total")).toContainText("45 min");
  await page.locator("#day-3 .plan-block button").first().click();
  await expect(page.locator("#block-duration")).toHaveValue("45");
  await expect(page.locator("#block-start-bpm")).toHaveValue("80");
  await expect(page.locator("#block-target-bpm")).toHaveValue("140");
  await expect(page.locator("#block-notes")).toHaveValue("Cuidado com a mão direita");
  await expect(page.locator("#block-metronome")).toHaveAttribute("aria-pressed", "true");

  // The library exercise is untouched: adding it again brings its own defaults.
  await page.locator("#day-3-select").click();
  await addFromLibrary(page, "Escalas maiores");
  await expect(page.locator("#block-duration")).toHaveValue("15");
});

test("the tools group offers the metronome, tuner and recorder chips", async ({ page }) => {
  await addFromLibrary(page, "Escalas maiores");
  await expect(page.locator("#block-tools button")).toHaveCount(3);
  await expect(page.locator("#block-metronome")).toBeVisible();
});

test("notes are saved after one second without typing", async ({ page }) => {
  await addFromLibrary(page, "Escalas maiores");
  await page.locator("#block-notes").fill("sem sair do campo");
  // The notes leave after 1 s idle; the field is never blurred.
  await page.waitForTimeout(1500);
  await savedAll(page);
  await page.reload();
  await page.locator("#day-3 .plan-block button").first().click();
  await expect(page.locator("#block-notes")).toHaveValue("sem sair do campo");
});

test("refused values keep the previous one with a message", async ({ page }) => {
  await addFromLibrary(page, "Escalas maiores");

  await page.locator("#block-duration").fill("7");
  await page.locator("#block-duration").blur();
  await expect(page.locator("#block-duration-error")).toBeVisible();
  await expect(page.locator("#block-duration")).toHaveValue("15");
  await expect(page.locator("#day-3-total")).toContainText("15 min");

  await page.locator("#block-start-bpm").fill("39");
  await page.locator("#block-start-bpm").blur();
  await expect(page.locator("#block-start-bpm-error")).toBeVisible();
  await expect(page.locator("#block-start-bpm")).toHaveValue("60");

  await page.locator("#block-notes").fill("x".repeat(2001));
  await expect(page.locator("#block-notes-error")).toBeVisible();
  await page.locator("#block-notes").blur();
  await expect(page.locator("#block-notes")).toHaveValue("");
});

test("two blocks of the same exercise are independent", async ({ page }) => {
  await addFromLibrary(page, "Escalas maiores");
  await addFromLibrary(page, "Escalas maiores");
  const blocks = page.locator("#day-3 .plan-block button");

  await blocks.nth(0).click();
  await page.locator("#block-duration").fill("60");
  await page.locator("#block-duration").blur();
  await page.locator("#block-metronome").click();

  await blocks.nth(1).click();
  await expect(page.locator("#block-duration")).toHaveValue("15");
  await expect(page.locator("#block-metronome")).toHaveAttribute("aria-pressed", "false");
  await expect(page.locator("#day-3-total")).toContainText("1h 15");
  await savedAll(page);
});
