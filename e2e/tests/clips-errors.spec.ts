import { test, expect } from "@playwright/test";
import { openNewExercise, signInFresh } from "../support/exercises";
import { fillClip, LINK_FORMS } from "../support/clips";

// US2: clear, specific errors for invalid input (quickstart § 3).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewExercise(page);
});

async function submit(page: import("@playwright/test").Page) {
  await page.locator("#add-clip").click();
}

test("a link that is not YouTube shows its message beside the link field", async ({ page }) => {
  await fillClip(page, { url: "https://example.com/watch?v=dQw4w9WgXcQ", end: "1:00" });
  await submit(page);

  await expect(page.locator("#clip_url_error")).toBeVisible();
  await expect(page.locator("#clip_url")).toHaveAttribute("aria-invalid", "true");
  await expect(page.locator("#clip_url")).toHaveAttribute("aria-describedby", /clip_url_error/);
  await expect(page.locator("#clip_start_error")).toHaveCount(0);
  await expect(page.locator("#clip_end_error")).toHaveCount(0);
  await expect(page.locator(".clip-row")).toHaveCount(0);
});

test("a malformed start shows its message beside the start field", async ({ page }) => {
  await fillClip(page, { url: LINK_FORMS[0], start: "2:7x", end: "3:00" });
  await submit(page);

  await expect(page.locator("#clip_start_error")).toBeVisible();
  await expect(page.locator("#clip_url_error")).toHaveCount(0);
  await expect(page.locator("#clip_end_error")).toHaveCount(0);
  await expect(page.locator(".clip-row")).toHaveCount(0);
});

test("an end before the start shows its message beside the end field", async ({ page }) => {
  await fillClip(page, { url: LINK_FORMS[0], start: "1:30", end: "1:00" });
  await submit(page);

  await expect(page.locator("#clip_end_error")).toBeVisible();
  await expect(page.locator("#clip_start_error")).toHaveCount(0);
  await expect(page.locator(".clip-row")).toHaveCount(0);
});

test("several problems are shown at once and the typed values are kept", async ({ page }) => {
  await fillClip(page, { url: "nope", start: "2:7x", end: "9:9", name: "My riff" });
  await submit(page);

  await expect(page.locator("#clip_url_error")).toBeVisible();
  await expect(page.locator("#clip_start_error")).toBeVisible();
  await expect(page.locator("#clip_end_error")).toBeVisible();
  await expect(page.locator("#clip_url")).toHaveValue("nope");
  await expect(page.locator("#clip_start")).toHaveValue("2:7x");
  await expect(page.locator("#clip_name")).toHaveValue("My riff");
  await expect(page.locator(".clip-row")).toHaveCount(0);
});

test("focus moves to the first invalid field", async ({ page }) => {
  await fillClip(page, { url: LINK_FORMS[0], start: "2:7x", end: "" });
  await submit(page);

  await expect(page.locator("#clip_start")).toBeFocused();
});

test("a failed add is announced in the alert region, which clears on the next edit", async ({ page }) => {
  await fillClip(page, { url: "nope", end: "1:00" });
  await submit(page);

  await expect(page.locator("#clip-alert[role=alert]")).toHaveText(/\S/);
  await expect(page.locator("#clip_url")).toHaveAttribute("aria-invalid", "true");

  await page.locator("#clip_url").fill(LINK_FORMS[0]);
  await expect(page.locator("#clip-alert")).toHaveText("");
});

test("errors disappear once the input is fixed and added", async ({ page }) => {
  await fillClip(page, { url: "nope", end: "1:00" });
  await submit(page);
  await expect(page.locator("#clip_url_error")).toBeVisible();

  await page.locator("#clip_url").fill(LINK_FORMS[0]);
  await expect(page.locator("#clip_url_error")).toHaveCount(0);
  await submit(page);
  await expect(page.locator(".clip-row")).toHaveCount(1);
});

test("an empty end is not an error: start, end and name are optional (#70)", async ({ page }) => {
  await fillClip(page, { url: LINK_FORMS[0], end: "" });
  await submit(page);

  await expect(page.locator("#clip_end_error")).toHaveCount(0);
  await expect(page.locator(".clip-row")).toHaveCount(1);
});
