import { test, expect } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip, LINK_FORMS } from "../support/clips";

// US4: preview in the editor (quickstart § 4).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewExercise(page);
});

test("preview is client-only, never dirties the form and closes on remove", async ({ page }) => {
  const platform: string[] = [];
  page.on("request", (r) => {
    if (/youtube(-nocookie)?\.com\/iframe_api|youtube\.com\/embed/.test(r.url())) platform.push(r.url());
  });

  await fillExercise(page, { name: "Preview me" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "Draft" });
  await saveExercise(page);
  await addClip(page, { url: LINK_FORMS[0], end: "0:30", name: "Unsaved" });
  expect(platform).toHaveLength(0);

  const loop = page.locator(".clip-row input[type=checkbox][name$='[loop]']").nth(1);
  await loop.check();

  await page.locator("[data-clip-preview]").nth(1).click();
  await expect(page.locator("#clip-preview")).toBeVisible();
  await expect(page.locator("#clip-preview-player-loop")).toHaveAttribute("aria-pressed", "true");

  // Player controls neither dirty the form nor change the stored loop (SC-005).
  await page.locator("#clip-preview-player-loop").click();
  await expect(loop).toBeChecked();

  await page.locator("#clip-remove-" + (await page.locator(".clip-row").nth(1).getAttribute("id"))!.replace("clip-row-", "")).click();
  await expect(page.locator("#clip-preview")).toBeHidden();
});
