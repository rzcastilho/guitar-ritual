import { expect, type APIRequestContext, type Page } from "@playwright/test";

export type TemplateText = { name: string; instructions: string };

export type TemplateInput = {
  key: string;
  category?: string;
  default_duration_minutes?: number;
  default_start_bpm?: number;
  default_target_bpm?: number;
  texts: Record<string, TemplateText>;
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
