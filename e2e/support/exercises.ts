import { expect, type Page } from "@playwright/test";
import { signIn } from "./auth";

/** Signs in as a fresh user so each test owns an empty library. */
export async function signInFresh(page: Page) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await signIn(page, { sub: `exercises-${id}`, email: `exercises-${id}@example.com`, name: "Exercise Tester" });
}

export type ExerciseValues = {
  name?: string;
  category?: string;
  duration?: string;
  startBpm?: string;
  targetBpm?: string;
  instructions?: string;
};

/** Opens the new-exercise editor. */
export async function openNewExercise(page: Page, query = "") {
  await page.goto(`/exercises/new${query}`);
  await expect(page.locator("#exercise-form")).toBeVisible();
  // The LiveView must be connected before typing, or its first patch would drop input.
  await expect(page.locator(".phx-connected")).toBeVisible();
}

/** Fills the editor with `values`; omitted fields keep their current value. */
export async function fillExercise(page: Page, values: ExerciseValues) {
  if (values.name !== undefined) await page.locator("#exercise_name").fill(values.name);
  if (values.category) await page.locator(`#exercise_category_${values.category}`).check();
  if (values.duration) await page.locator("#exercise_default_duration_minutes").fill(values.duration);
  if (values.startBpm) await page.locator("#exercise_default_start_bpm").fill(values.startBpm);
  if (values.targetBpm) await page.locator("#exercise_default_target_bpm").fill(values.targetBpm);
  if (values.instructions !== undefined) await page.locator("#exercise_instructions").fill(values.instructions);
}

/** Presses Save and waits for the confirmation. */
export async function saveExercise(page: Page) {
  await page.locator("#save-exercise").click();
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
}

/** Creates an exercise through the editor, leaving the page on the saved exercise. */
export async function createExercise(page: Page, values: ExerciseValues & { name: string }) {
  await openNewExercise(page);
  await fillExercise(page, values);
  await saveExercise(page);
}

/** Seeds `count` exercises for the signed-in user (test-only endpoint of the e2e build). */
export async function seedExercises(page: Page, count: number, prefix = "Seed") {
  const csrf = await page.locator("meta[name='csrf-token']").getAttribute("content");
  const response = await page.request.post("/__test__/exercises/seed", {
    form: { count: String(count), prefix, _csrf_token: csrf ?? "" },
  });
  expect(response.status()).toBe(204);
}

/** Opens the list and waits until its LiveView is connected. */
export async function openList(page: Page, query = "") {
  await page.goto(`/exercises${query}`);
  await expect(page.locator("#exercises-heading")).toBeVisible();
  await expect(page.locator(".phx-connected")).toBeVisible();
}
