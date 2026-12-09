import { expect, type Page } from "@playwright/test";

export { createExercise, signInFresh } from "./exercises";

export type SeedGroup = {
  day: number;
  count: number;
  duration_minutes: number;
  instructions?: string;
  notes?: string;
  tools?: string[];
  /** Blocks' tempos (40-240); the seed's defaults are 60 and 120. */
  start_bpm?: number;
  target_bpm?: number;
  clips?: SeedClip[];
};

export type SeedClip = { video_id: string; start?: number; end: number; name?: string; loop?: boolean };

async function csrf(page: Page) {
  return (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
}

/** Opens the Plan screen and waits until its LiveView is connected. */
export async function openPlan(page: Page) {
  await page.goto("/plan");
  await expect(page.locator("#plan-heading")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
}

/** Opens the Plan screen with a plan already created and waits for the drawn week. */
export async function openPlanBoard(page: Page) {
  await openPlan(page);
  await expect(page.locator("#day-1")).toBeVisible();
}

/** Opens the Plan screen, creates the plan and waits for the drawn week. */
export async function createPlanBoard(page: Page) {
  await openPlan(page);
  await page.locator("#create-plan").click();
  await expect(page.locator("#day-1")).toBeVisible();
}

/** Seeds the signed-in user's plan (test-only endpoint of the e2e build). */
export async function seedPlan(page: Page, blocks: SeedGroup[] = []) {
  const form: Record<string, string> = { _csrf_token: await csrf(page) };
  blocks.forEach((group, index) => {
    form[`blocks[${index}][day]`] = String(group.day);
    form[`blocks[${index}][count]`] = String(group.count);
    form[`blocks[${index}][duration_minutes]`] = String(group.duration_minutes);
    if (group.instructions !== undefined) form[`blocks[${index}][instructions]`] = group.instructions;
    if (group.notes !== undefined) form[`blocks[${index}][notes]`] = group.notes;
    if (group.start_bpm !== undefined) form[`blocks[${index}][start_bpm]`] = String(group.start_bpm);
    if (group.target_bpm !== undefined) form[`blocks[${index}][target_bpm]`] = String(group.target_bpm);
  });
  const fields = Object.entries(form).map(([key, value]) => [key, value]);
  blocks.forEach((group, index) => {
    for (const tool of group.tools ?? []) fields.push([`blocks[${index}][tools][]`, tool]);
    (group.clips ?? []).forEach((clip, n) => {
      const prefix = `blocks[${index}][clips][${n}]`;
      fields.push([`${prefix}[video_id]`, clip.video_id], [`${prefix}[start]`, String(clip.start ?? 0)]);
      fields.push([`${prefix}[end]`, String(clip.end)], [`${prefix}[name]`, clip.name ?? `Clip ${n + 1}`]);
      fields.push([`${prefix}[loop]`, String(clip.loop ?? false)]);
    });
  });
  const response = await page.request.post("/__test__/plans/seed", {
    headers: { "content-type": "application/x-www-form-urlencoded" },
    data: new URLSearchParams(fields).toString(),
  });
  expect(response.status()).toBe(204);
}

/** Makes the next plan change fail once on the server. */
export async function failNextChange(page: Page) {
  const response = await page.request.post("/__test__/plans/fail-next-change", {
    form: { _csrf_token: await csrf(page) },
  });
  expect(response.status()).toBeLessThan(300);
}

/** Number of blocks currently drawn on the screen. */
export function drawnBlocks(page: Page) {
  return page.locator("#plan-board .plan-block");
}

/** Activates the library item of `name` on the selected day. */
export async function addFromLibrary(page: Page, name: string) {
  await page.locator("#library-items button", { hasText: name }).first().click();
}

/** The week card region of the Plan screen. */
export function weekCard(page: Page) {
  return page.locator("#plan-week-card");
}

export type StepperField = "duration" | "start-bpm" | "target-bpm";

/** Presses the − or + button of a block editor stepper. */
export async function stepper(page: Page, field: StepperField, dir: "decrease" | "increase") {
  await page.locator(`#block-${field}-stepper-${dir}`).click();
}
