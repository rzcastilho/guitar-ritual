import { test, expect, type Page } from "@playwright/test";
import { createExercise, fillExercise, openNewExercise, signInFresh } from "../support/exercises";
import { addClip, fillClip, LINK_FORMS } from "../support/clips";

// Clips and the unsaved-changes rules (FR-010, quickstart § 4).

async function reopenSaved(page: Page) {
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();
}

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Spider walk" });
  await reopenSaved(page);
});

test("adding a clip makes the editor dirty", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
  await page.locator("#unsaved-stay").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeHidden();
});

test("toggling loop and removing a clip are unsaved changes", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();

  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  await page.goBack();
  await expect(page.locator(".clip-row")).toHaveCount(1);
  await expect(page.locator(".phx-connected")).toBeVisible();

  await page.locator(".clip-row input[type=checkbox][name$='[loop]']").check();
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
  await page.locator("#unsaved-stay").click();

  await page.locator(".clip-row").first().locator(".clip-remove").click();
  await expect(page.locator(".clip-row")).toHaveCount(0);
  await page.locator("#back-to-list").click();
  await expect(page.locator("#unsaved-changes-dialog")).toBeVisible();
});

test("typing in the clip fields alone is not an unsaved change", async ({ page }) => {
  await fillClip(page, { url: LINK_FORMS[0], start: "0:10", end: "1:00", name: "Draft" });
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  await expect(page.locator("#unsaved-changes-dialog")).toHaveCount(0);
});

test("a clip-only change in another tab makes this save stale; Overwrite replaces the list", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "From A" });
  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();

  const other = await page.context().newPage();
  await other.goto(page.url());
  await expect(other.locator(".phx-connected")).toBeVisible();
  await expect(other.locator(".clip-row")).toHaveCount(1);

  await other.locator(".clip-row").first().locator(".clip-remove").click();
  await other.locator("#save-exercise").click();
  await expect(other.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();

  await fillExercise(page, { instructions: "Mine" });
  await page.locator("#save-exercise").click();
  await expect(page.locator("#stale-exercise-dialog")).toBeVisible();
  await page.locator("#stale-overwrite").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();

  await reopenSaved(page);
  await expect(page.locator(".clip-name")).toHaveText(["From A"]);
});

test("offline add shows the message and keeps what was typed", async ({ page, context }) => {
  await fillClip(page, { url: LINK_FORMS[0], start: "0:10", end: "1:00", name: "Typed" });

  await context.setOffline(true);
  await page.locator("#add-clip").click();
  await expect(page.locator("#clip-alert")).toContainText(/\S/);
  await expect(page.locator(".clip-row")).toHaveCount(0);
  await expect(page.locator("#clip_url")).toHaveValue(LINK_FORMS[0]);
  await expect(page.locator("#clip_name")).toHaveValue("Typed");

  // Typing continues while offline.
  await page.locator("#clip_name").fill("Typed more");
  await expect(page.locator("#clip_name")).toHaveValue("Typed more");

  await context.setOffline(false);
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#clip_name")).toHaveValue("Typed more");
  await page.locator("#add-clip").click();
  await expect(page.locator(".clip-row")).toHaveCount(1);
});

test("a new editor stays clean until a clip is added", async ({ page }) => {
  await openNewExercise(page);
  await fillClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await page.locator("#back-to-list").click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
});
