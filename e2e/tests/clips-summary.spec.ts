import { test, expect } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip, LINK_FORMS } from "../support/clips";

// US5: the clip count in the summary table and the library (quickstart § 5); the summary is one
// count row per kind of material since #52.

test("summary follows add and remove before save, and the library shows the count", async ({ page }) => {
  await signInFresh(page);
  await openNewExercise(page);
  await fillExercise(page, { name: "Counted" });

  const count = page.locator("#summary-clips-count");
  await expect(page.locator("#summary-material")).toBeVisible();
  await expect(count).toHaveText("0");

  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await expect(count).toHaveText("1");
  await addClip(page, { url: LINK_FORMS[0], end: "0:30" });
  await expect(count).toHaveText("2");

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(count).toHaveText("1");

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(count).toHaveText("0");

  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await addClip(page, { url: LINK_FORMS[0], end: "0:30" });
  await saveExercise(page);

  await page.goto("/exercises");
  await expect(page.locator(".exercise-row-material").first()).toHaveText(/\b2\b/);
});

test.describe("pt-BR", () => {
  test.use({ locale: "pt-BR" });

  test("the summary table is captioned in Portuguese", async ({ page }) => {
    await signInFresh(page);
    await openNewExercise(page);
    await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
    await expect(page.locator("#summary-clips-count")).toHaveText("1");
    await expect(page.locator("#summary-material caption")).toHaveText("Material anexado");
    await expect(page.locator("#summary-clips-row th")).toHaveText("Trechos de vídeo");
  });
});
