import { test, expect, type Page } from "@playwright/test";
import { openPlanBoard, seedPlan, signInFresh } from "../support/plans";

// 069 US4 (FR-011, R-08): on Free the Note Reader chip of a plan block is marked "Pro", opens the
// explanation and changes nothing; a block that already has it on can turn it off.

async function setTier(page: Page, tier: "free" | "pro") {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/tier", { form: { tier, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

test.use({ locale: "en-US" });

test.describe("069 plan Note Reader Pro", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await setTier(page, "free");
    await seedPlan(
      page,
      [
        { day: 2, count: 1, duration_minutes: 15 },
        { day: 3, count: 1, duration_minutes: 15, tools: ["note_reader"] },
      ],
      { name: "Pro note reader", active: true },
    );
    await openPlanBoard(page);
  });

  test("a block without it: the chip is marked Pro, explains and stays off after a reload", async ({ page }) => {
    await page.locator("#day-2 .plan-block-select").first().click();
    const chip = page.locator("#block-note_reader");
    await expect(chip.locator("#block-note_reader-pro-tag")).toHaveText("Pro");
    await expect(page.locator("#block-metronome .tag")).toHaveCount(0);

    await chip.click();
    await expect(page.locator("#pro-explanation")).toBeVisible();
    await expect(page.locator("#pro-explanation")).toHaveAttribute("role", "status");
    await expect(chip).toHaveAttribute("aria-pressed", "false");
    await expect(page.locator("#plan-alert")).toHaveText("");

    await page.reload();
    await expect(page.locator("#day-2")).toBeVisible();
    await page.locator("#day-2 .plan-block-select").first().click();
    await expect(page.locator("#block-note_reader")).toHaveAttribute("aria-pressed", "false");
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
  });

  test("a block that has it on is not marked and can turn it off", async ({ page }) => {
    await page.locator("#day-3 .plan-block-select").first().click();
    const chip = page.locator("#block-note_reader");
    await expect(chip).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator("#block-note_reader-pro-tag")).toHaveCount(0);

    await chip.click();
    await expect(chip).toHaveAttribute("aria-pressed", "false");
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
    await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);

    await page.reload();
    await page.locator("#day-3 .plan-block-select").first().click();
    await expect(page.locator("#block-note_reader")).toHaveAttribute("aria-pressed", "false");
  });

  test("the metronome, tuner and recorder chips stay free", async ({ page }) => {
    await page.locator("#day-2 .plan-block-select").first().click();
    for (const tool of ["metronome", "tuner", "recorder"]) {
      await page.locator(`#block-${tool}`).click();
      await expect(page.locator(`#block-${tool}`)).toHaveAttribute("aria-pressed", "true");
    }
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
  });
});
