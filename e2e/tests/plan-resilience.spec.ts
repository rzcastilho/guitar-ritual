import { test, expect } from "@playwright/test";
import {
  addFromLibrary,
  createExercise,
  drawnBlocks,
  failNextChange,
  openPlan,
  signInFresh,
} from "../support/plans";
import { expectIndicator } from "../support/states";

// US4: unsaved changes stay visible and are resent in order, once (quickstart § 5).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Escalas", duration: "15" });
  await createExercise(page, { name: "Arpejos", duration: "15" });
  await openPlan(page);
  await page.locator("#create-plan").click();
  await expect(page.locator("#day-1")).toBeVisible();
  await page.locator("#day-3-select").click();
});

const unsaved = (page: import("@playwright/test").Page) => page.locator(".plan-board [data-pending='true']");

test("offline edits show unsaved markers and are saved exactly once when back online", async ({ page, context }) => {
  await context.setOffline(true);
  await expect(page.locator(".plan-board")).toBeVisible();

  await addFromLibrary(page, "Escalas");
  await addFromLibrary(page, "Arpejos");
  await expect(drawnBlocks(page)).toHaveCount(2);

  await expect(unsaved(page).first()).toBeVisible();
  await expect(page.locator("#day-3[data-pending='true']")).toBeVisible();
  await expect(page.locator("#offline-banner")).toBeVisible();
  await expect(page.locator("#offline-pending")).toBeVisible();

  await context.setOffline(false);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(unsaved(page)).toHaveCount(0);
  await expectIndicator(page, "#plan-save-indicator", "saved");

  await page.reload();
  await expect(page.locator("#day-3 .plan-block-name")).toHaveText(["Escalas", "Arpejos"]);
  await expect(drawnBlocks(page)).toHaveCount(2);
});

test("a failed change is retried after a backoff and saved once", async ({ page }) => {
  await failNextChange(page);
  await addFromLibrary(page, "Escalas");
  await expect(drawnBlocks(page)).toHaveCount(1);
  await expectIndicator(page, "#plan-save-indicator", "not_saved");

  await page.locator("#plan-save-retry").click();
  await expectIndicator(page, "#plan-save-indicator", "saved");
  await expect(unsaved(page)).toHaveCount(0);

  await page.reload();
  await expect(drawnBlocks(page)).toHaveCount(1);
});

test("changes not resent before a reload are lost by design", async ({ page, context }) => {
  await context.setOffline(true);
  await addFromLibrary(page, "Escalas");
  await expect(unsaved(page).first()).toBeVisible();

  // The leave guard would ask; the reload is a deliberate discard.
  page.on("dialog", (dialog) => dialog.accept());
  await page.reload({ waitUntil: "commit" }).catch(() => undefined);
  await context.setOffline(false);
  await openPlan(page);
  await expect(drawnBlocks(page)).toHaveCount(0);
});
