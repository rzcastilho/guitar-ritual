import { expect, type APIRequestContext, type Page } from "@playwright/test";

export type TemplateText = { name: string; instructions: string };

export type TemplateClip = {
  url: string;
  start_seconds?: number;
  end_seconds?: number;
  name?: string;
  loop?: boolean;
};

export type TemplateAudioItem = TemplateClip & { kind?: "backing" | "reference" };

/** A note is `[string 1-6, position >= 1, fret 0-24 or "x", technique or null]`. */
export type TemplateTabNote = [number, number, number | "x", string | null];

export type TemplateTablature = { signature: string; measures: number; notes: TemplateTabNote[] };

/** One element of the `tablatures` list of a template item (049): a tablature with a label and a tempo hint. */
export type TemplateVariation = TemplateTablature & { label: string | null; tempo_hint: number | null };

export type TemplateInput = {
  key: string;
  category?: string;
  default_duration_minutes?: number;
  default_start_bpm?: number;
  default_target_bpm?: number;
  texts: Record<string, TemplateText>;
  tuning?: "standard" | "drop_d" | "half_step_down";
  clips?: TemplateClip[];
  audio_items?: TemplateAudioItem[];
  tablature?: TemplateTablature;
  /** The 049 list shape; never sent together with `tablature`. */
  tablatures?: TemplateVariation[];
  fretboard?: Record<string, unknown>;
  chords?: unknown[];
  chord_label_mode?: "notes" | "intervals";
};

/** Mints a team token through the test-only route of the e2e build (needs the route of T044). */
export async function mintTeamToken(request: APIRequestContext, label = "e2e") {
  const response = await request.post("/__test__/team/identities", { data: { label } });
  expect(response.status()).toBe(201);
  const body = (await response.json()) as { token: string };
  return body.token;
}

/** A template with Portuguese text in the `PUT /team/templates` item format. */
export function template(key: string, name: string, overrides: Partial<TemplateInput> = {}): TemplateInput {
  return {
    key,
    category: "technique",
    default_duration_minutes: 10,
    default_start_bpm: 60,
    default_target_bpm: 100,
    texts: { pt: { name, instructions: `Instruções de ${name}` }, en: { name, instructions: `How to ${name}` } },
    ...overrides,
  };
}

/** A valid clip in the `PUT /team/templates` item format. */
export function clip(overrides: Partial<TemplateClip> = {}): TemplateClip {
  return { url: "https://youtu.be/dQw4w9WgXcQ", start_seconds: 30, end_seconds: 95, name: "Shape E", loop: true, ...overrides };
}

/** A valid audio item in the `PUT /team/templates` item format. */
export function audioItem(overrides: Partial<TemplateAudioItem> = {}): TemplateAudioItem {
  return {
    url: "https://audio.fretmonk.test/backing-a-major-90.mp3",
    start_seconds: 0,
    end_seconds: 120,
    name: "Backing in A",
    kind: "backing",
    loop: false,
    ...overrides,
  };
}

/** A valid one-measure tablature. */
export function tablature(overrides: Partial<TemplateTablature> = {}): TemplateTablature {
  return {
    signature: "4/4",
    measures: 1,
    notes: [
      [6, 1, 5, null],
      [6, 3, 7, "h"],
      [5, 5, 4, null],
      [5, 7, "x", null],
    ],
    ...overrides,
  };
}

/** A valid tablature of the list shape: `tablature()` plus a label and a tempo hint. */
export function variation(label: string | null, overrides: Partial<TemplateVariation> = {}): TemplateVariation {
  return { ...tablature(), label, tempo_hint: null, ...overrides };
}

/** A valid fretboard diagram (scale mode, whole neck) in the form the editor produces. */
export function diagram(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    mode: "scale",
    root: 0,
    scale: "major",
    chord: "major",
    chord_root: 0,
    extras: [],
    highlights: [0],
    strings: [true, true, true, true, true, true],
    label: "interval",
    mirrored: false,
    marks: [],
    name: "",
    region: { kind: "whole", from: 0, to: 17, shape: "E", position: 1 },
    ...overrides,
  };
}

/** A template with all five material fields set. */
export function templateWithMaterial(key: string, name: string, overrides: Partial<TemplateInput> = {}): TemplateInput {
  return template(key, name, {
    tuning: "drop_d",
    clips: [clip(), clip({ start_seconds: 100, end_seconds: 160, name: "Shape A" })],
    audio_items: [audioItem(), audioItem({ kind: "reference", name: "Reference" })],
    tablature: tablature(),
    fretboard: diagram(),
    ...overrides,
  });
}

/** Pushes `templates` through the real `PUT /team/templates` and returns the per-key results. */
export async function pushTemplates(request: APIRequestContext, token: string, templates: TemplateInput[]) {
  const response = await request.put("/team/templates", {
    headers: { authorization: `Bearer ${token}` },
    data: { templates },
  });
  expect(response.status()).toBe(200);
  return response.json();
}

/** Mints a token and loads `templates` in one step. */
export async function loadTemplates(request: APIRequestContext, templates: TemplateInput[]) {
  const token = await mintTeamToken(request);
  return pushTemplates(request, token, templates);
}

/**
 * Opens the read-only view of the listed template whose row contains `text`. A template row
 * offers only Customize (contracts/ui-exercise-list.md § 2), so the view is reached at its
 * address, `/exercises/{id}`.
 */
export async function openTemplateView(page: Page, text: string) {
  await page.locator("#exercise-search").fill(text);
  const row = page.locator("#exercises li[data-origin=template]", { hasText: text });
  await expect(row).toHaveCount(1);
  const id = ((await row.getAttribute("id")) ?? "").replace(/^exercises-/, "");
  await page.goto(`/exercises/${id}`);
  await expect(page.locator("#template-view")).toBeVisible();
}

/** Opens the editor with a copy of the listed template whose row contains `text` (its Customize link). */
export async function customizeTemplate(page: Page, text: string) {
  await page.locator("#exercise-search").fill(text);
  const row = page.locator("#exercises li[data-origin=template]", { hasText: text });
  await expect(row).toHaveCount(1);
  await row.locator("a[id^=customize-]").click();
  await expect(page.locator("#exercise-form")).toBeVisible();
}

export async function openLibrary(page: Page) {
  await page.goto("/exercises");
  await expect(page.locator("#exercises-heading")).toBeVisible();
}
