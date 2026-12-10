import { test, expect } from "@playwright/test";
import { addFromLibrary, createExercise, openPlan, signInFresh } from "../support/plans";

// US4: leaving with unsaved changes warns; a clean plan never does (quickstart § 5).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Escalas", duration: "15" });
  await openPlan(page);
  await page.locator("#create-plan").click();
  await expect(page.locator("#day-1")).toBeVisible();
});

test("unsaved: the menu link and Practice today show the dialog", async ({ page, context }) => {
  await context.setOffline(true);
  await addFromLibrary(page, "Escalas");
  await expect(page.locator(".plan-board [data-pending='true']").first()).toBeVisible();

  await page.locator("#practice-today").click();
  await expect(page.locator("#plan-leave-dialog")).toBeVisible();
  await expect(page).toHaveURL(/\/plan/);
  await page.locator("#plan-leave-stay").click();
  await expect(page.locator("#plan-leave-dialog")).toBeHidden();

  await page.locator("nav a[href='/exercises']").first().click();
  await expect(page.locator("#plan-leave-dialog")).toBeVisible();
  await page.locator("#plan-leave-stay").click();
  await expect(page).toHaveURL(/\/plan/);
});

test("Leave anyway proceeds", async ({ page, context }) => {
  await context.setOffline(true);
  await addFromLibrary(page, "Escalas");
  await expect(page.locator(".plan-board [data-pending='true']").first()).toBeVisible();
  await context.setOffline(false);
  await context.setOffline(true);

  await page.locator("#practice-today").click();
  await expect(page.locator("#plan-leave-dialog")).toBeVisible();
  await context.setOffline(false);
  await page.locator("#plan-leave-discard").click();
  await expect(page).toHaveURL(/\/practice/);
});

test("reload with unsaved changes triggers beforeunload; a clean state does not", async ({ page, context }) => {
  let prompted = 0;
  page.on("dialog", async (dialog) => {
    if (dialog.type() === "beforeunload") prompted += 1;
    await dialog.accept();
  });

  await page.reload();
  await expect(page.locator("#day-1")).toBeVisible();
  expect(prompted).toBe(0);

  await context.setOffline(true);
  await addFromLibrary(page, "Escalas");
  await expect(page.locator(".plan-board [data-pending='true']").first()).toBeVisible();
  const prevented = await page.evaluate(() => {
    const event = new Event("beforeunload", { cancelable: true });
    window.dispatchEvent(event);
    return event.defaultPrevented;
  });
  expect(prevented).toBe(true);
});

test("clean state: no prompt when leaving", async ({ page }) => {
  await addFromLibrary(page, "Escalas");
  await expect(page.locator(".plan-board [data-pending='true']")).toHaveCount(0);
  await page.locator("#practice-today").click();
  await expect(page).toHaveURL(/\/practice/);
  await expect(page.locator("#plan-leave-dialog")).toHaveCount(0);
});
