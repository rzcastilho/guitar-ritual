import { test, expect, type Page } from "@playwright/test";
import { armDelete, createExercise, failNextDelete, openList, signInFresh } from "../support/exercises";
import { addFromLibrary, createPlanBoard } from "../support/plans";

// US2: two-press delete from the list (quickstart § 4, contracts/ui-exercise-list.md § 4).

// The `fail-next-delete` seam is global to the server: the tests of this file must not overlap.
test.describe.configure({ mode: "serial" });

function rowOf(page: Page, name: string) {
  return page.locator("#exercises li", { hasText: name });
}

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await createExercise(page, { name: "Alpha" });
  await createExercise(page, { name: "Bravo", category: "theory" });
  await createExercise(page, { name: "Charlie" });
  await openList(page);
});

test("a single press deletes nothing, the second press deletes and updates the count", async ({ page }) => {
  const button = rowOf(page, "Bravo").locator("[data-two-press-delete]");
  await armDelete(page, "#exercises li:has-text('Bravo') [data-two-press-delete]");
  await expect(button).toHaveAccessibleName(/Confirmar exclusão de Bravo/);
  await expect(page.locator("#exercises li")).toHaveCount(3);
  await expect(page.locator("#exercises-count")).toContainText("3 exercícios: 3 seus, 0 modelos");

  await button.click();
  await expect(rowOf(page, "Bravo")).toHaveCount(0);
  await expect(page.locator("#exercises-count")).toContainText("2 exercícios: 2 seus, 0 modelos");
  await expect(page.locator("#exercises-announcer")).toContainText("Exercício excluído");
});

test("focus moves to the next row's action, then the previous one, then the heading", async ({ page }) => {
  await armDelete(page, "#exercises li:has-text('Bravo') [data-two-press-delete]");
  await rowOf(page, "Bravo").locator("[data-two-press-delete]").click();
  await expect(rowOf(page, "Bravo")).toHaveCount(0);
  await expect(rowOf(page, "Charlie").locator("a").first()).toBeFocused();

  await armDelete(page, "#exercises li:has-text('Charlie') [data-two-press-delete]");
  await rowOf(page, "Charlie").locator("[data-two-press-delete]").click();
  await expect(rowOf(page, "Alpha").locator("a").first()).toBeFocused();

  await armDelete(page, "#exercises li:has-text('Alpha') [data-two-press-delete]");
  await rowOf(page, "Alpha").locator("[data-two-press-delete]").click();
  await expect(page.locator("#exercises-heading")).toBeFocused();
});

test("Escape, moving focus, clicking elsewhere and arming another button revert to idle", async ({ page }) => {
  const alpha = rowOf(page, "Alpha").locator("[data-two-press-delete]");
  const bravo = rowOf(page, "Bravo").locator("[data-two-press-delete]");

  await alpha.focus();
  await page.keyboard.press("Enter");
  await expect(alpha).toHaveAttribute("data-state", "armed");
  await page.keyboard.press("Escape");
  await expect(alpha).toHaveAttribute("data-state", "idle");

  await alpha.click();
  await page.keyboard.press("Tab");
  await expect(alpha).toHaveAttribute("data-state", "idle");

  await alpha.click();
  await page.locator("#exercises-heading").click();
  await expect(alpha).toHaveAttribute("data-state", "idle");

  await alpha.click();
  await expect(alpha).toHaveAttribute("data-state", "armed");
  await bravo.click();
  await expect(alpha).toHaveAttribute("data-state", "idle");
  await expect(bravo).toHaveAttribute("data-state", "armed");
  await expect(page.locator("#exercises li")).toHaveCount(3);
});

test("a failed delete keeps the row and shows the alert", async ({ page }) => {
  await armDelete(page, "#exercises li:has-text('Alpha') [data-two-press-delete]");
  await failNextDelete(page);
  await rowOf(page, "Alpha").locator("[data-two-press-delete]").click();

  await expect(rowOf(page, "Alpha").locator("[role=alert]")).toContainText("não foi excluído");
  await expect(rowOf(page, "Alpha").locator("[data-two-press-delete]")).toHaveAttribute("data-state", "idle");
  await expect(page.locator("#exercises li")).toHaveCount(3);
});

test("going offline keeps the row and never queues the delete", async ({ page, context }) => {
  await armDelete(page, "#exercises li:has-text('Alpha') [data-two-press-delete]");
  await context.setOffline(true);
  await rowOf(page, "Alpha").locator("[data-two-press-delete]").click();
  await expect(rowOf(page, "Alpha").locator("[role=alert]")).toContainText("não foi excluído");
  await context.setOffline(false);
  await expect(page.locator("#exercises li")).toHaveCount(3);
});

test("the armed button shows how many plan blocks use the exercise", async ({ page }) => {
  await createPlanBoard(page);
  await addFromLibrary(page, "Alpha");
  await addFromLibrary(page, "Alpha");
  await openList(page);

  const alpha = rowOf(page, "Alpha");
  await alpha.locator("[data-two-press-delete]").click();
  await expect(alpha.locator(".delete-impact")).toContainText("2");
  await expect(alpha.locator("[data-two-press-delete]")).toHaveAttribute("aria-describedby", /delete-impact-/);
  await expect(rowOf(page, "Charlie").locator(".delete-impact")).toBeEmpty();
});

test("the editor delete is two-press, shows the impact and returns to the list", async ({ page }) => {
  await createPlanBoard(page);
  await addFromLibrary(page, "Alpha");
  await page.goto("/exercises");
  await rowOf(page, "Alpha").locator("a").first().click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();

  const button = page.locator("#delete-exercise");
  await armDelete(page, "#delete-exercise");
  await expect(page.locator(".delete-impact")).toContainText("1");
  await button.click();
  await expect(page).toHaveURL(/\/exercises(\?.*)?$/);
  await expect(rowOf(page, "Alpha")).toHaveCount(0);
});

test("a failed editor delete keeps the exercise and shows the alert", async ({ page }) => {
  await rowOf(page, "Alpha").locator("a").first().click();
  await expect(page.locator("#exercise-form")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();

  await armDelete(page, "#delete-exercise");
  await failNextDelete(page);
  await page.locator("#delete-exercise").click();
  await expect(page.locator("#exercise-form [role=alert]", { hasText: "não foi excluído" })).toBeVisible();
  await expect(page.locator("#delete-exercise")).toHaveAttribute("data-state", "idle");
  await expect(page).toHaveURL(/\/exercises\/[0-9a-f-]{36}/);
});
