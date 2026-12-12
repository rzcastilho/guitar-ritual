import { test, expect } from "@playwright/test";
import { fillExercise, openNewExercise, saveExercise, signInFresh } from "../support/exercises";
import { addClip, fillClip, LINK_FORMS, VIDEO_ID } from "../support/clips";

// US1: add a clip to an exercise (quickstart § 2).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewExercise(page);
});

test("a valid link and interval become a row with interval and duration", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], start: "2:15", end: "3:00" });

  const row = page.locator(".clip-row").first();
  await expect(row.locator(".clip-times")).toContainText("2:15–3:00");
  await expect(row.locator(".clip-times")).toContainText("0:45");
  await expect(row.locator(".clip-name")).not.toBeEmpty();
  await expect(page.locator("#clips-empty")).toHaveCount(0);
  await expect(page.locator("#clip-status")).not.toBeEmpty();
});

for (const [index, link] of LINK_FORMS.entries()) {
  test(`link form ${index + 1} is accepted: ${link}`, async ({ page }) => {
    await addClip(page, { url: link, end: "1:00" });
    await expect(page.locator(`.clip-row input[name$="[video_id]"]`).first()).toHaveValue(VIDEO_ID);
  });
}

test("a typed name is kept and an unnamed clip still shows a name", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await addClip(page, { url: LINK_FORMS[0], end: "1:00", name: "Intro riff" });

  const names = (await page.locator(".clip-name").allTextContents()).map(n => n.trim());
  expect(names[1]).toBe("Intro riff");
  expect(names[0]).not.toBe("");
});

test("a link alone is a clip of the whole video, without a length (#70)", async ({ page }) => {
  await fillExercise(page, { name: "Link only" });
  await addClip(page, { url: LINK_FORMS[0], start: "", end: "" });

  const row = page.locator(".clip-row").first();
  await expect(row.locator(".clip-interval")).toHaveText(/vídeo inteiro|whole video/);
  await expect(row.locator(".clip-duration")).toHaveCount(0);
  await expect(row.locator(".clip-name")).not.toBeEmpty();

  await saveExercise(page);
  await page.reload();
  await expect(page.locator(".clip-row .clip-interval").first()).toHaveText(/vídeo inteiro|whole video/);
});

test("the same video can be added twice", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], start: "0:10", end: "0:20" });
  await addClip(page, { url: LINK_FORMS[1], start: "0:30", end: "0:40" });
  await expect(page.locator(".clip-row")).toHaveCount(2);
});

test("after adding, the fields are empty and the link field has focus", async ({ page }) => {
  await addClip(page, { url: LINK_FORMS[0], start: "0:10", end: "0:20", name: "Riff" });

  for (const id of ["clip_url", "clip_start", "clip_end", "clip_name"]) {
    await expect(page.locator(`#${id}`)).toHaveValue("");
  }
  await expect(page.locator("#clip_url")).toBeFocused();
});

test("Enter in the link field adds the clip and does not save the exercise", async ({ page }) => {
  await fillExercise(page, { name: "Unsaved" });
  await fillClip(page, { url: LINK_FORMS[0], end: "1:00" });
  await page.locator("#clip_url").press("Enter");

  await expect(page.locator(".clip-row")).toHaveCount(1);
  await expect(page).toHaveURL(/\/exercises\/new$/);
  await expect(page.locator("#exercise-save-indicator [data-state='saved']")).toHaveCount(0);
});

test("add is visible within one second", async ({ page }) => {
  await fillClip(page, { url: LINK_FORMS[0], end: "1:00" });
  const started = Date.now();
  await page.locator("#add-clip").click();
  await expect(page.locator(".clip-row")).toHaveCount(1, { timeout: 1_000 });
  expect(Date.now() - started).toBeLessThan(1_000);
});

test("save and reload restore every clip", async ({ page }) => {
  await fillExercise(page, { name: "With clips" });
  await addClip(page, { url: LINK_FORMS[0], start: "2:15", end: "3:00", name: "First" });
  await addClip(page, { url: LINK_FORMS[1], end: "0:30" });
  const before = await page.locator(".clip-row").evaluateAll(rows =>
    rows.map(row => ({
      name: row.querySelector(".clip-name")?.textContent,
      times: row.querySelector(".clip-times")?.textContent?.replace(/\s+/g, " ").trim(),
    })),
  );

  await saveExercise(page);
  await expect(page).toHaveURL(/\/exercises\/[0-9a-f-]{36}/);
  await page.reload();
  await expect(page.locator(".phx-connected")).toBeVisible();

  await expect(page.locator(".clip-row")).toHaveCount(2);
  const after = await page.locator(".clip-row").evaluateAll(rows =>
    rows.map(row => ({
      name: row.querySelector(".clip-name")?.textContent,
      times: row.querySelector(".clip-times")?.textContent?.replace(/\s+/g, " ").trim(),
    })),
  );
  expect(after).toEqual(before);
});
