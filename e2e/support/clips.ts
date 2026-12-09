import { expect, type Page } from "@playwright/test";

export type ClipValues = {
  url: string;
  start?: string;
  end: string;
  name?: string;
};

/** A valid video id the e2e oEmbed fake answers with 200. */
export const VIDEO_ID = "dQw4w9WgXcQ";

/** Every link form of FR-002 with the id above. */
export const LINK_FORMS = [
  `https://www.youtube.com/watch?v=${VIDEO_ID}`,
  `https://youtu.be/${VIDEO_ID}?t=90`,
  `youtube.com/watch?feature=share&v=${VIDEO_ID}#t=5`,
  `https://music.youtube.com/watch?v=${VIDEO_ID}`,
  `https://m.youtube.com/watch?v=${VIDEO_ID}`,
  `https://www.youtube-nocookie.com/embed/${VIDEO_ID}`,
  `https://www.youtube.com/shorts/${VIDEO_ID}`,
  `https://www.youtube.com/live/${VIDEO_ID}`,
];

/** Types the add-clip fields without submitting. */
export async function fillClip(page: Page, values: ClipValues) {
  await page.locator("#clip_url").fill(values.url);
  await page.locator("#clip_start").fill(values.start ?? "");
  await page.locator("#clip_end").fill(values.end);
  await page.locator("#clip_name").fill(values.name ?? "");
}

/** Fills the add-clip fields and presses "Add clip". */
export async function addClip(page: Page, values: ClipValues) {
  const before = await page.locator(".clip-row").count();
  await fillClip(page, values);
  await page.locator("#add-clip").click();
  await expect(page.locator(".clip-row")).toHaveCount(before + 1);
}

/** Presses a clip row's Remove button and waits for the row to go (clip rows share the `.clip-row` class). */
export async function removeClip(page: Page, index = 0) {
  const before = await page.locator(".clip-row").count();
  await page.locator(".clip-row").nth(index).locator(".clip-remove").click();
  await expect(page.locator(".clip-row")).toHaveCount(before - 1);
}
