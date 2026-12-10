import { test, expect } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip, LINK_FORMS } from "../support/clips";

// US5: clip rows in the summary table and the library (quickstart § 5).

test("summary follows add and remove before save, and the library shows the count", async ({ page }) => {
  await signInFresh(page);
  await openNewExercise(page);
  await fillExercise(page, { name: "Counted" });

  const rows = page.locator("#summary-clips tr");
  await expect(page.locator("#summary-videos")).toHaveCount(0);
  await expect(page.locator("#summary-instructions-only")).toBeVisible();

  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await expect(page.locator("#summary-material")).toBeVisible();
  await expect(rows).toHaveCount(1);
  await addClip(page, { url: LINK_FORMS[0], end: "0:30" });
  await expect(rows).toHaveCount(2);
  await expect(rows.first().locator("td")).not.toBeEmpty();

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(rows).toHaveCount(1);

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(page.locator("#summary-material")).toBeHidden();
  await expect(page.locator("#summary-instructions-only")).toBeVisible();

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
    await expect(page.locator("#summary-clips tr")).toHaveCount(1);
    await expect(page.locator("#summary-material caption")).toHaveText("Material anexado");
    await addClip(page, { url: LINK_FORMS[0], end: "0:30" });
    await expect(page.locator("#summary-clips tr")).toHaveCount(2);
  });
});
