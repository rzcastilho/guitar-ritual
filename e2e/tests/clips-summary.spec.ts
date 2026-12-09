import { test, expect } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip, LINK_FORMS } from "../support/clips";

// US5: video count in the summary and the library (quickstart § 5).

test("summary follows add and remove before save, and the library shows the count", async ({ page }) => {
  await signInFresh(page);
  await openNewExercise(page);
  await fillExercise(page, { name: "Counted" });

  const material = page.locator("#summary-videos");
  await expect(page.locator("#summary-instructions-only")).toBeVisible();

  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await expect(material).toHaveText(/\b1\b/);
  await addClip(page, { url: LINK_FORMS[0], end: "0:30" });
  await expect(material).toHaveText(/\b2\b/);

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(material).toHaveText(/\b1\b/);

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

  test("the count is pluralised in Portuguese", async ({ page }) => {
    await signInFresh(page);
    await openNewExercise(page);
    await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
    await expect(page.locator("#summary-videos")).toHaveText("1 vídeo");
    await addClip(page, { url: LINK_FORMS[0], end: "0:30" });
    await expect(page.locator("#summary-videos")).toHaveText("2 vídeos");
  });
});
