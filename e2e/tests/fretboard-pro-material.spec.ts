import { test, expect, type Page } from "@playwright/test";
import { saveExercise, fillExercise, signInFresh } from "../support/exercises";
import { activate, openNewWithFretboard, pickMark, pickMode, pickRegion, storedFretboard, storedMarks } from "../support/fretboard";

// 069 US4 (FR-005, FR-008, R-08): on Free the region kinds other than Whole neck, CAGED and the
// Manual drawing tools are marked "Pro" and explain instead of changing the diagram; removing a
// region or a mark stays free.

async function setTier(page: Page, tier: "free" | "pro") {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/tier", { form: { tier, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

const regionOf = async (page: Page) => ((await storedFretboard(page)) as { region: { kind: string } }).region;

test.use({ locale: "en-US" });

test.describe("069 fretboard Pro material", () => {
  test("Free: region options and Manual are marked Pro, explain and change nothing", async ({ page }) => {
    await signInFresh(page);
    await setTier(page, "free");
    await openNewWithFretboard(page);

    await expect(page.locator("#fretboard-mode-manual-pro-tag")).toHaveText("Pro");
    await pickMode(page, "scale");

    for (const kind of ["frets", "nps", "caged"]) {
      await expect(page.locator(`#fretboard-region-${kind}-pro-tag`)).toHaveText("Pro");
    }
    await expect(page.locator("#fretboard-region-whole-pro-tag")).toHaveCount(0);

    for (const kind of ["frets", "nps", "caged"]) {
      await page.locator(`#fretboard-region-${kind}`).click();
      await expect(page.locator("#pro-explanation")).toBeVisible();
      await expect(page.locator(`#fretboard-region-${kind}`)).toHaveAttribute("aria-pressed", "false");
    }
    expect((await regionOf(page)).kind).toBe("whole");

    await page.locator("#fretboard-mode-manual").click();
    await expect(page.locator("#pro-explanation")).toBeVisible();
    await expect(page.locator("#fretboard-mode-manual")).toHaveAttribute("aria-pressed", "false");
    expect(((await storedFretboard(page)) as { mode: string }).mode).toBe("scale");

    // The scale tools stay free.
    await page.locator("#fretboard-scale").selectOption("minor");
    expect(((await storedFretboard(page)) as { scale: string }).scale).toBe("minor");
  });

  test("Free: a stored region and marks can be removed, the root keeps the CAGED shape", async ({ page }) => {
    await signInFresh(page);
    await setTier(page, "pro");

    // A CAGED diagram, saved while the account was Pro.
    await openNewWithFretboard(page);
    await fillExercise(page, { name: "Com CAGED" });
    await pickMode(page, "scale");
    await pickRegion(page, "caged");
    const stored = ((await storedFretboard(page)) as { region: { shape: string; position: number } }).region;
    await saveExercise(page);

    await setTier(page, "free");
    await page.reload();
    await expect(page.locator("#fretboard-mode")).toBeVisible();
    await expect(page.locator("#fretboard-shape-pro-tag")).toHaveText("Pro");

    await page.locator("#fretboard-shape button").nth(2).click();
    await expect(page.locator("#pro-explanation")).toBeVisible();
    expect(((await storedFretboard(page)) as { region: { shape: string } }).region.shape).toBe(stored.shape);

    await page.locator("#fretboard-root-2").click();
    const after = ((await storedFretboard(page)) as { region: { kind: string; shape: string; position: number } }).region;
    expect(after).toMatchObject({ kind: "caged", shape: stored.shape, position: stored.position });

    // Removing the region is free.
    await pickRegion(page, "whole");
    expect((await regionOf(page)).kind).toBe("whole");
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
    await saveExercise(page);
  });

  test("Free: clicking a stored mark removes it, an empty position adds none, Clear works", async ({ page }) => {
    await signInFresh(page);
    await setTier(page, "pro");

    await openNewWithFretboard(page);
    await fillExercise(page, { name: "Com marcas" });
    await pickMode(page, "manual");
    await pickMark(page, "root");
    await activate(page, 6, 3);
    await activate(page, 5, 5);
    await pickMark(page, "third");
    await activate(page, 4, 7);
    expect(await storedMarks(page)).toHaveLength(3);
    await saveExercise(page);

    await setTier(page, "free");
    await page.reload();
    await expect(page.locator("#fretboard-manual")).toBeVisible();
    await expect(page.locator("#fretboard-marks-pro-tag")).toHaveText("Pro");
    await expect(page.locator("#fretboard-start-pro-tag")).toHaveText("Pro");
    await expect(page.locator("#fretboard-mode-manual-pro-tag")).toHaveCount(0);

    // The palette explains and does not change the mark type.
    await page.locator("#fretboard-mark-fifth").click();
    await expect(page.locator("#pro-explanation")).toBeVisible();
    await expect(page.locator("#fretboard-mark-fifth")).toHaveAttribute("aria-pressed", "false");

    await activate(page, 1, 9);
    expect(await storedMarks(page)).toHaveLength(3);

    await activate(page, 4, 7);
    expect(await storedMarks(page)).toHaveLength(2);

    await page.locator("#fretboard-clear").click();
    expect(await storedMarks(page)).toHaveLength(0);
    await saveExercise(page);
  });
});
