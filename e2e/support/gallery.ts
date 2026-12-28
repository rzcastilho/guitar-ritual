import { expect, type APIRequestContext, type Page } from "@playwright/test";

export type PlanText = { title: string; description?: string };

export type PlanBlockInput = {
  template: string;
  day: number;
  position: number;
  duration_minutes: number;
  start_bpm?: number;
  target_bpm?: number;
  tools?: string[];
};

export type PlanInput = {
  key: string;
  level: "beginner" | "intermediate" | "advanced";
  topics: string[];
  texts: Record<string, PlanText>;
  blocks: PlanBlockInput[];
};

/** A plan with pt/en text in the `PUT /team/content` item format. */
export function plan(key: string, title: string, overrides: Partial<PlanInput> = {}): PlanInput {
  return {
    key,
    level: "beginner",
    topics: ["technique"],
    texts: {
      pt: { title, description: `Descrição de ${title}` },
      en: { title, description: `About ${title}` },
    },
    blocks: [{ template: "chromatic-1-2-3-4", day: 1, position: 1, duration_minutes: 10, start_bpm: 60, target_bpm: 80 }],
    ...overrides,
  };
}

/** Pushes plans through the real `PUT /team/content` and returns the per-key results. */
export async function pushPlans(
  request: APIRequestContext,
  token: string,
  plans: PlanInput[],
  templates: unknown[] = [],
) {
  const data = templates.length > 0 ? { templates, plans } : { plans };
  const response = await request.put("/team/content", {
    headers: { authorization: `Bearer ${token}` },
    data,
  });
  expect(response.status()).toBe(200);
  return response.json();
}

/** Grants a fresh identity starter content: `templates.json` + `plans.json` through the team operation. */
export async function loadStarterPlans(request: APIRequestContext) {
  const response = await request.post("/__test__/team/starter-plans");
  expect(response.ok()).toBeTruthy();
}

/** Bulk-inserts `count` listed plans directly (performance only; no records). */
export async function seedManyPlans(request: APIRequestContext, count = 5000) {
  const response = await request.post("/__test__/gallery/seed-many", { data: { count } });
  expect(response.ok()).toBeTruthy();
}

/** Deletes every gallery plan; call before `DELETE /__test__/team/templates`. */
export async function deleteAllPlans(request: APIRequestContext) {
  const response = await request.delete("/__test__/team/plans");
  expect(response.status()).toBe(204);
}

/** Makes the next plan copy fail at `step` (test-only seam; one use). */
export async function failNextCopy(request: APIRequestContext, step: "exercises" | "plan" | "blocks") {
  const response = await request.post("/__test__/plans/fail-next-copy", { data: { step } });
  expect(response.status()).toBe(204);
}

/** Records `count` copies for the signed-in user as made just now (rate-limit tests). */
export async function seedCopies(request: APIRequestContext, count: number) {
  const response = await request.post("/__test__/plans/seed-copies", { data: { count } });
  expect(response.status()).toBe(204);
}

export type PublishValues = {
  title: string;
  description?: string;
  level?: "beginner" | "intermediate" | "advanced";
  topics?: string[];
};

/** Publishes the signed-in user's plan through the real publish flow (form, preview, confirm). */
export async function publishPlan(page: Page, planId: string, values: PublishValues) {
  await page.goto(`/plan/${planId}/publish`);
  await expect(page.locator("#publish-form")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#publish-title").fill(values.title);
  await page.locator("#publish-description").fill(values.description ?? `About ${values.title}`);
  await page.locator(`label.chip:has(#publish-level-${values.level ?? "beginner"})`).click();
  for (const topic of values.topics ?? ["technique"]) {
    await page.locator(`label.chip:has(#publish-topic-${topic})`).click();
  }
  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-preview")).toBeVisible();
  await page.locator("#publish-confirm").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#plan-published")).toBeVisible();
}

/** Opens the gallery and waits until its LiveView is connected. */
export async function openGallery(page: Page, query = "") {
  await page.goto(`/gallery${query}`);
  await expect(page.locator("#gallery-heading")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
}

/** Opens the update page of a published plan, applies `values` to the prefilled form and confirms (038). */
export async function updatePublication(page: Page, planId: string, values: Partial<PublishValues> = {}) {
  await page.goto(`/plan/${planId}/publish/update`);
  await expect(page.locator("#publish-form")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  if (values.title !== undefined) await page.locator("#publish-title").fill(values.title);
  if (values.description !== undefined) await page.locator("#publish-description").fill(values.description);
  await page.locator("#publish-continue").click();
  await expect(page.locator("#publish-preview")).toBeVisible();
  await page.locator("#publish-confirm").click();
  await expect(page).toHaveURL(new RegExp(`/plan/${planId}$`));
  await expect(page.locator("#plan-action-status")).toBeVisible();
}

/** Withdraws a published plan through the real confirmation on the Plan screen (038). */
export async function withdrawPublication(page: Page, planId: string) {
  await page.goto(`/plan/${planId}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#plan-withdraw").click();
  await expect(page.locator("#plan-withdraw-panel")).toBeVisible();
  await page.locator("#plan-withdraw-confirm").click();
  await expect(page.locator("#plan-published")).toHaveCount(0);
  await expect(page.locator("#plan-publish")).toBeVisible();
}

/** Changes the duration of the first block of `day` on a second tab of the same session (038). */
export async function editPlanBlock(page: Page, planId: string, day: number) {
  const other = await page.context().newPage();
  await other.goto(`/plan/${planId}`);
  await expect(other.locator(".phx-connected").first()).toBeVisible();
  await other.locator(`#day-${day} .plan-block-select`).first().click();
  const before = Number(await other.locator("#block-duration").inputValue());
  await other.locator("#block-duration-stepper-increase").click();
  await expect(other.locator("#block-duration")).toHaveValue(String(before + 5));
  await other.close();
}

export type ReportValues = { reason: string; comment?: string };

/** Opens a community publication's detail page and waits until its LiveView is connected. */
export async function openPublication(page: Page, publicationId: string) {
  await page.goto(`/gallery/publications/${publicationId}`);
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await expect(page.locator(".phx-connected").first()).toBeVisible();
}

/** Opens the report panel of the current publication, picks the reason, types the comment and sends. */
export async function sendReport(page: Page, values: ReportValues) {
  await page.locator("#gallery-report-button").click();
  await expect(page.locator("#report-panel")).toBeVisible();
  await page.locator(`label.chip:has(#report-reason-${values.reason})`).click();
  if (values.comment !== undefined) await page.locator("#report-comment").fill(values.comment);
  await page.locator("#report-send").click();
}

export type ReportDelivery = {
  type: string;
  report_id: string;
  submitted_at: string;
  publication: { id: string; title: string; url: string };
  author: { id: string; name: string };
  reason: { code: string; label: string };
  comment: { content_type: string; text: string };
  reporter: { id: string | null; name: string };
};

/** Forgets the deliveries recorded by the simulated team endpoint and makes it answer 200. */
export async function resetReportChannel(request: APIRequestContext) {
  await request.post("/__test__/reports/channel/recover");
  const response = await request.delete("/__test__/reports/channel/deliveries");
  expect(response.ok()).toBeTruthy();
}

export async function setReportChannelFailing(request: APIRequestContext, failing: boolean) {
  const response = await request.post(`/__test__/reports/channel/${failing ? "fail" : "recover"}`);
  expect(response.ok()).toBeTruthy();
}

/** The bodies the simulated team endpoint received (for one publication when given). */
export async function reportDeliveries(request: APIRequestContext, publicationId?: string): Promise<ReportDelivery[]> {
  const query = publicationId ? `?publication_id=${publicationId}` : "";
  const response = await request.get(`/__test__/reports/channel/deliveries${query}`);
  expect(response.ok()).toBeTruthy();
  return (await response.json()).deliveries;
}

export type TeamModerationResult = {
  publication: { id: string; state: string };
  outcome: "changed" | "no_change";
  prior_state: string;
  record_id: number;
};

/** Withdraws a publication through the real `POST /team/publications/:id/withdraw` route (040). */
export async function teamWithdraw(
  request: APIRequestContext,
  token: string,
  publicationId: string,
  reason?: string,
): Promise<TeamModerationResult> {
  const response = await request.post(`/team/publications/${publicationId}/withdraw`, {
    headers: { authorization: `Bearer ${token}` },
    data: reason === undefined ? {} : { reason },
  });
  expect(response.status()).toBe(200);
  return response.json();
}

export type ModerationRecord = {
  id: number;
  occurred_at: string;
  action: string;
  outcome: string;
  refusal: string | null;
  identity_label: string | null;
  publication_id: string | null;
  prior_state: string | null;
  resulting_state: string | null;
  reason: string | null;
};

/** The team's moderation records through the real `GET /team/moderation/records` route (040). */
export async function moderationRecords(
  request: APIRequestContext,
  token: string,
  publicationId?: string,
): Promise<ModerationRecord[]> {
  const query = publicationId ? `?publication_id=${publicationId}` : "";
  const response = await request.get(`/team/moderation/records${query}`, {
    headers: { authorization: `Bearer ${token}` },
  });
  expect(response.status()).toBe(200);
  return (await response.json()).records;
}

/** Restores a publication through the real `POST /team/publications/:id/restore` route (040). */
export async function teamRestore(
  request: APIRequestContext,
  token: string,
  publicationId: string,
  reason?: string,
): Promise<TeamModerationResult> {
  const response = await request.post(`/team/publications/${publicationId}/restore`, {
    headers: { authorization: `Bearer ${token}` },
    data: reason === undefined ? {} : { reason },
  });
  expect(response.status()).toBe(200);
  return response.json();
}

export type TeamReport = {
  id: string;
  reason: string;
  reason_label: string;
  comment: string | null;
  reporter: { account_id: string | null; display_name: string };
  submitted_at: string;
  forwarded: boolean;
};

export type TeamReports = {
  publication: { id: string; state: string; title: string; author: { account_id: string; display_name: string } };
  reports: TeamReport[];
  record_id: number;
};

/** Reads a publication's reports through the real `GET /team/publications/:id/reports` route (040). */
export async function teamReports(request: APIRequestContext, token: string, publicationId: string): Promise<TeamReports> {
  const response = await request.get(`/team/publications/${publicationId}/reports`, {
    headers: { authorization: `Bearer ${token}` },
  });
  expect(response.status()).toBe(200);
  return response.json();
}

/**
 * Sets the signed-in user's publication of `planId` back to "signed-in users only", as a
 * publication made before 059 reads (test-only seam; the product has no action that narrows reach).
 */
export async function makeSignedInOnly(page: Page, planId: string) {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/publications/signed-in-only", {
    headers: { "content-type": "application/x-www-form-urlencoded" },
    data: new URLSearchParams({ _csrf_token: csrf, plan_id: planId }).toString(),
  });
  expect(response.status()).toBe(204);
}
