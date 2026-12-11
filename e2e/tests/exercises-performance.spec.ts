import { test, expect } from "@playwright/test";
import { openList, seedExercises, signInFresh } from "../support/exercises";

// FR-018, SC-002: with 500 exercises the list is usable in under 2 s and a search updates in
// under 1 s.
test("500 exercises: list usable < 2 s, search update < 1 s", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/exercises");
  await seedExercises(page, 500);

  const started = Date.now();
  await page.goto("/exercises", { waitUntil: "load" });
  await expect(page.locator("#exercises li").first()).toBeVisible();
  await expect(page.locator("#exercise-search")).toBeVisible();
  expect(Date.now() - started).toBeLessThan(2000);
  await expect(page.locator(".phx-connected")).toBeVisible();
  await expect(page.locator("#exercises-count")).toContainText("500 exercícios: 500 seus, 0 modelos");

  const searchStarted = Date.now();
  await page.locator("#exercise-search").fill("Seed 042");
  await expect(page.locator("#exercises-count")).toContainText("1 exercício: 1 seu, 0 modelos");
  expect(Date.now() - searchStarted).toBeLessThan(1000);
});
