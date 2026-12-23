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
  /** The exercise's audio links; `start`/`end` in seconds. */
  audio?: SeedAudio[];
  /** The exercise's tablature (compact notes `[string, position, fret | "x", technique | null]`). */
  tablature?: SeedTablature;
  /** The exercise's labeled tablatures in order (049); wins over `tablature`. */
  tablatures?: SeedVariation[];
  /** Tuning of `tablatures`. */
  tuning?: SeedTablature["tuning"];
  /** The exercise's fretboard diagram, the editor's configuration (absent: Blank). */
  fretboard?: Record<string, unknown>;
  /** The exercise's chord diagrams, in the stored shape (absent: none). */
  chords?: Record<string, unknown>[];
  /** How the chord boxes label their circles: `notes` (default) or `intervals`. */
  chord_label_mode?: string;
};

export type SeedVariation = {
  label: string | null;
  signature?: "4/4" | "3/4" | "6/8";
  measures?: number;
  /** A whole number 40-240. */
  tempo_hint?: number | null;
  notes?: [number, number, number | "x", string | null][];
};

export type SeedTablature = {
  signature: "4/4" | "3/4" | "6/8";
  measures: number;
  notes: [number, number, number | "x", string | null][];
  tuning?: "standard" | "drop_d" | "half_step_down";
};

export type SeedAudio = {
  url: string;
  start?: number;
  end?: number;
  name?: string;
  kind?: "backing" | "reference";
  loop?: boolean;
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
export async function seedPlan(
  page: Page,
  blocks: SeedGroup[] = [],
  options: { name?: string; active?: boolean } = {},
): Promise<string> {
  const form: Record<string, string> = { _csrf_token: await csrf(page) };
  if (options.name !== undefined) form.name = options.name;
  if (options.active !== undefined) form.active = String(options.active);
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
    if (group.tablatures) {
      const list = group.tablatures.map((v) => ({
        label: v.label,
        signature: v.signature ?? "4/4",
        measures: v.measures ?? 1,
        tempo_hint: v.tempo_hint ?? null,
        notes: v.notes ?? [],
      }));
      fields.push([`blocks[${index}][tablatures]`, JSON.stringify(list)]);
      if (group.tuning) fields.push([`blocks[${index}][tuning]`, group.tuning]);
    } else if (group.tablature) {
      const { tuning, ...tablature } = group.tablature;
      fields.push([`blocks[${index}][tablature]`, JSON.stringify(tablature)]);
      if (tuning) fields.push([`blocks[${index}][tuning]`, tuning]);
    }
    if (group.fretboard) fields.push([`blocks[${index}][fretboard]`, JSON.stringify(group.fretboard)]);
    if (group.chords) fields.push([`blocks[${index}][chords]`, JSON.stringify(group.chords)]);
    if (group.chord_label_mode) fields.push([`blocks[${index}][chord_label_mode]`, group.chord_label_mode]);
    (group.audio ?? []).forEach((item, n) => {
      const prefix = `blocks[${index}][audio][${n}]`;
      fields.push([`${prefix}[url]`, item.url]);
      if (item.start !== undefined) fields.push([`${prefix}[start]`, String(item.start)]);
      if (item.end !== undefined) fields.push([`${prefix}[end]`, String(item.end)]);
      if (item.name) fields.push([`${prefix}[name]`, item.name]);
      if (item.kind) fields.push([`${prefix}[kind]`, item.kind]);
      if (item.loop) fields.push([`${prefix}[loop]`, "true"]);
    });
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
  expect(response.status()).toBe(200);
  return (await response.json()).plan_id;
}

/** Opens "Meus planos" and waits until its LiveView is connected. */
export async function openPlans(page: Page) {
  await page.goto("/plans");
  await expect(page.locator("#plans-heading")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
}

/** The row of the plan named `name` on "Meus planos". */
export function plansRow(page: Page, name: string) {
  return page.locator("#plans-list > li").filter({ hasText: name });
}

/**
 * Creates one more plan for the signed-in user through "Meus planos" ("Novo plano" makes a plan
 * with the default name, which is then renamed in place). Ends on "Meus planos" and returns the id.
 */
export async function seedNamedPlan(page: Page, { name, active }: { name: string; active?: boolean }): Promise<string> {
  await openPlans(page);
  await page.locator("#plans-new").click();
  await expect(page).toHaveURL(/\/plan\/[0-9a-f-]+$/);
  const id = new URL(page.url()).pathname.split("/").pop() ?? "";
  await expect(page.locator("#plan-heading")).toBeVisible();

  await openPlans(page);
  await page.locator(`#plans-rename-${id}`).click();
  await page.locator(`#plans-rename-form-${id} input[name='plan[name]']`).fill(name);
  await page.locator(`#plans-rename-form-${id} button[type='submit']`).click();
  await expect(page.locator(`#plans-name-${id}`)).toHaveText(name);
  if (active) await activatePlan(page, name);
  return id;
}

/** Creates `count` plans named `<prefix> 1` … `<prefix> <count>`. */
export async function seedPlans(page: Page, count: number, prefix = "Plan") {
  for (let n = 1; n <= count; n++) await seedNamedPlan(page, { name: `${prefix} ${n}` });
}

/** Opens the plan named `name` from "Meus planos" and waits for it to be the one shown. */
export async function selectPlan(page: Page, name: string) {
  if (!new URL(page.url()).pathname.startsWith("/plans")) await openPlans(page);
  await plansRow(page, name).locator("a[id^='plans-open-']").click();
  await expect(page.locator("#plan-heading")).toHaveText(name);
}

/** Activates the plan named `name` on "Meus planos" (others stay as they are) and waits for its tag. */
export async function activatePlan(page: Page, name: string) {
  if (new URL(page.url()).pathname !== "/plans") await openPlans(page);
  await plansRow(page, name).locator("button[id^='plans-activate-']").click();
  await expect(plansRow(page, name).locator("[id^='plans-active-tag-']")).toBeVisible();
}

/** Deactivates the plan named `name` on "Meus planos" and waits for its tag to go. */
export async function deactivatePlan(page: Page, name: string) {
  if (new URL(page.url()).pathname !== "/plans") await openPlans(page);
  await plansRow(page, name).locator("button[id^='plans-deactivate-']").click();
  await expect(plansRow(page, name).locator("[id^='plans-active-tag-']")).toHaveCount(0);
}

/** Arms and confirms the two-press delete button of `button`, waiting for the armed state in between. */
export async function deletePlanTwice(page: Page, button: ReturnType<Page["locator"]>) {
  await button.click();
  await expect(button).toHaveAttribute("data-state", "armed");
  await button.click();
}

/** Makes the next plan change fail once on the server. */
export async function failNextChange(page: Page) {
  const response = await page.request.post("/__test__/plans/fail-next-change", {
    form: { _csrf_token: await csrf(page) },
  });
  expect(response.status()).toBeLessThan(300);
}

/**
 * Waits until the stored plan has `count` blocks. The board draws a change at once and sends it in
 * the background, so leaving the page right after drawing can lose it: this reads the stored plan
 * in a second tab and leaves the first one alone.
 */
export async function expectStoredBlocks(page: Page, count: number) {
  await expect(async () => {
    const other = await page.context().newPage();
    try {
      await openPlanBoard(other);
      await expect(drawnBlocks(other)).toHaveCount(count, { timeout: 2_000 });
    } finally {
      await other.close();
    }
  }).toPass({ timeout: 15_000 });
}

/** Number of blocks currently drawn on the screen. */
export function drawnBlocks(page: Page) {
  return page.locator(".plan-board .plan-block");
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

/** Makes the next ready-made plan copy fail once, after `step`. */
export async function failNextCopy(page: Page, step: "exercises" | "plan" | "blocks") {
  const response = await page.request.post("/__test__/plans/fail-next-copy", {
    form: { _csrf_token: await csrf(page), step },
  });
  expect(response.status()).toBeLessThan(300);
}

/** Records `count` copy requests, dated now, for the signed-in user. */
export async function seedCopies(page: Page, count: number) {
  const response = await page.request.post("/__test__/plans/seed-copies", {
    form: { _csrf_token: await csrf(page), count: String(count) },
  });
  expect(response.status()).toBeLessThan(300);
}
