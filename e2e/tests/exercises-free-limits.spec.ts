import { test, expect, type Page } from "@playwright/test";
import { addClip, removeClip, VIDEO_ID } from "../support/clips";
import { armDelete, createExercise, fillExercise, openList, openNewExercise, signInFresh } from "../support/exercises";

// Feature 068, US1: a refused exercise explains itself and loses nothing (AC1, AC5).
// Every limit value is read from the page or the server; the spec holds the Free count only
// where the seed endpoints need a number.
const FREE_EXERCISES = 30;

async function post(page: Page, path: string, form: Record<string, string>) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post(path, { form: { ...form, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

const setTier = (page: Page, tier: "free" | "pro") => post(page, "/__test__/tier", { tier });
const seedExercises = (page: Page, count: number) =>
  post(page, "/__test__/seed/exercises", { count: String(count), touch_order: "asc" });

test.describe("exercises: free limit", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await page.goto("/exercises");
  });

  test("at the limit Save explains itself, keeps the typed text and succeeds once there is room", async ({ page }) => {
    await seedExercises(page, FREE_EXERCISES);
    await setTier(page, "free");

    await openNewExercise(page);
    await fillExercise(page, { name: "Typed exercise", instructions: "Typed notes" });
    await page.locator("#save-exercise").click();

    const notice = page.locator("#exercise-limit-notice");
    await expect(notice).toBeVisible();
    await expect(notice).toContainText(String(FREE_EXERCISES));
    await expect(notice).toHaveAttribute("role", "alert");
    await expect(notice).toBeFocused();
    await expect(page.locator("#exercise_name")).toHaveValue("Typed exercise");
    await expect(page.locator("#exercise_instructions")).toHaveValue("Typed notes");

    // Make room in another tab of the same session, then save again without retyping.
    const other = await page.context().newPage();
    await openList(other);
    const row = "#exercises li:has-text('Seed 001') [data-two-press-delete]";
    await armDelete(other, row);
    await other.locator(row).click();
    await expect(other.locator("#exercises li", { hasText: "Seed 001" })).toHaveCount(0);
    await other.close();

    await page.locator("#save-exercise").click();
    await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
    await expect(page.locator("#exercise-limit-notice")).toHaveCount(0);
  });

  test("one below the limit the thirtieth exercise saves", async ({ page }) => {
    await seedExercises(page, FREE_EXERCISES - 1);
    await setTier(page, "free");

    await openNewExercise(page);
    await fillExercise(page, { name: "The thirtieth" });
    await page.locator("#save-exercise").click();

    await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
    await expect(page.locator("#exercise-limit-notice")).toHaveCount(0);
  });

  test("Pro is not refused at the Free count and sees no notice", async ({ page }) => {
    await seedExercises(page, FREE_EXERCISES);

    await openNewExercise(page);
    await fillExercise(page, { name: "Pro extra" });
    await page.locator("#save-exercise").click();

    await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
    await expect(page.locator("#exercise-limit-notice")).toHaveCount(0);
  });
});

// Feature 068, US3 (AC3, AC6, AC7): exercises above the limit stay, read-only, and can be deleted.
const READ_ONLY_EXERCISES = 10;
const MOVED_EXERCISES = FREE_EXERCISES + READ_ONLY_EXERCISES;
const READ_ONLY_TAGS = "[id^='exercise-read-only-tag-']";

test.describe("exercises: read-only after a move to Free", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await page.goto("/exercises");
    await seedExercises(page, MOVED_EXERCISES);
    await setTier(page, "free");
  });

  test("the oldest ten are read-only; one opens disabled, with Delete and no Save", async ({ page }) => {
    await openList(page);
    await expect(page.locator(READ_ONLY_TAGS)).toHaveCount(READ_ONLY_EXERCISES);
    await expect(page.locator("#exercises li:has-text('Seed 001')").locator(READ_ONLY_TAGS)).toHaveCount(1);
    await expect(page.locator("#exercises li:has-text('Seed 040')").locator(READ_ONLY_TAGS)).toHaveCount(0);

    await page.locator("#exercises li:has-text('Seed 001') a[id^='edit-']").click();

    const notice = page.locator("#exercise-read-only-notice");
    await expect(notice).toBeVisible();
    await expect(notice).toHaveAttribute("role", "alert");
    await expect(page.locator("#exercise_name")).toBeDisabled();
    await expect(page.locator("#save-exercise")).toHaveCount(0);
    await expect(page.locator("#delete-exercise")).toBeVisible();
  });

  test("deleting a read-only exercise works; deleting an editable one promotes the next", async ({ page }) => {
    await openList(page);

    const oldest = "#exercises li:has-text('Seed 001') [data-two-press-delete]";
    await armDelete(page, oldest);
    await page.locator(oldest).click();
    await expect(page.locator("#exercises li", { hasText: "Seed 001" })).toHaveCount(0);
    await expect(page.locator(READ_ONLY_TAGS)).toHaveCount(READ_ONLY_EXERCISES - 1);

    // "Seed 010" is the newest read-only one: deleting an editable exercise gives it back.
    await expect(page.locator("#exercises li:has-text('Seed 010')").locator(READ_ONLY_TAGS)).toHaveCount(1);
    const editable = "#exercises li:has-text('Seed 040') [data-two-press-delete]";
    await armDelete(page, editable);
    await page.locator(editable).click();
    await expect(page.locator("#exercises li", { hasText: "Seed 040" })).toHaveCount(0);
    await expect(page.locator("#exercises li:has-text('Seed 010')").locator(READ_ONLY_TAGS)).toHaveCount(0);
    await expect(page.locator(READ_ONLY_TAGS)).toHaveCount(READ_ONLY_EXERCISES - 2);
  });

  test("Pro shows no Tag", async ({ page }) => {
    await setTier(page, "pro");
    await openList(page);

    await expect(page.locator(READ_ONLY_TAGS)).toHaveCount(0);
  });
});


// Feature 068, US4 (AC1, AC2): extras above the Free limit are kept, playable and removable, but
// the exercise cannot grow. The counts are the story's own (6 clips, 3 tablatures).
const KEPT_CLIPS = 6;
const KEPT_TABLATURES = 3;

test.describe("exercises: extras above the free limit", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await createExercise(page, { name: "Many extras" });
    const id = page.url().match(/\/exercises\/([0-9a-f-]{36})/)?.[1] ?? "";
    expect(id).not.toBe("");
    await post(page, "/__test__/seed/clips", {
      exercise_id: id,
      count: String(KEPT_CLIPS),
      tablatures: String(KEPT_TABLATURES),
    });
    await setTier(page, "free");
    await page.goto(`/exercises/${id}`);
    await expect(page.locator(".phx-connected")).toBeVisible();
  });

  test("every clip and tablature is kept; adding is refused, removing works, room allows an add", async ({ page }) => {
    await expect(page.locator(".clip-row")).toHaveCount(KEPT_CLIPS);
    await expect(page.locator("#add-clip")).toBeDisabled();
    await expect(page.locator("#clips-limit-notice")).toBeVisible();
    await expect(page.locator("#tablatures-limit-notice")).toBeVisible();
    const initial = await page.locator("#tablature-editor").getAttribute("data-initial");
    expect(JSON.parse(initial ?? "{}").tablatures).toHaveLength(KEPT_TABLATURES);

    // A name edit saves with every extra kept.
    await fillExercise(page, { name: "Many extras, renamed" });
    await page.locator("#save-exercise").click();
    await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
    await page.reload();
    await expect(page.locator(".clip-row")).toHaveCount(KEPT_CLIPS);

    // Removing down to the limit's room (the limit is the notice's number) allows an add again.
    const limit = Number(((await page.locator("#clips-limit-notice").textContent()) ?? "").match(/\d+/)?.[0]);
    expect(limit).toBeGreaterThanOrEqual(1);
    for (let rows = KEPT_CLIPS; rows >= limit; rows -= 1) await removeClip(page);
    await expect(page.locator("#clips-limit-notice")).toHaveCount(0);
    await expect(page.locator("#add-clip")).toBeEnabled();
    await addClip(page, { url: `https://youtu.be/${VIDEO_ID}`, end: "1:00" });
    await expect(page.locator("#add-clip")).toBeDisabled();

    await page.locator("#save-exercise").click();
    await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toBeVisible();
    await page.reload();
    await expect(page.locator(".clip-row")).toHaveCount(limit);
  });
});
