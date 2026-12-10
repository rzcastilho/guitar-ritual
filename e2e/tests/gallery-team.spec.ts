import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import { deleteAllPlans, plan, pushPlans } from "../support/gallery";
import { loadTemplates, mintTeamToken, template } from "../support/templates";

// US5: the team loads and updates plans through `PUT /team/content`; users see the change on their
// next view. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });

const TEMPLATE_KEY = "chromatic-1-2-3-4";

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadTemplates(request, [template(TEMPLATE_KEY, "Cromático 1-2-3-4")]);
});

const titles = (page: import("@playwright/test").Page) =>
  page.locator("#gallery_plans [data-role=title]").allTextContents().then((all) => all.map((t) => t.trim()));

test("pushed plans appear in the gallery and an update changes what users see", async ({ page, request }) => {
  const token = await mintTeamToken(request);
  // Change records are append-only and outlive their plan, so the key is new on every run.
  const alfa = `team-alfa-${Date.now()}`;
  const results = await pushPlans(request, token, [
    plan(alfa, "Alfa do time"),
    plan("team-beta", "Beta do time"),
  ]);
  expect(results.plans.map((p: { status: string }) => p.status)).toEqual(["loaded", "loaded"]);

  await signInFresh(page);
  await page.goto("/gallery");
  await expect(page.locator("#gallery_plans > li")).toHaveCount(2);
  expect((await titles(page)).sort()).toEqual(["Alfa do time", "Beta do time"]);

  const updated = await pushPlans(request, token, [plan(alfa, "Alfa renovado")]);
  expect(updated.plans[0].status).toBe("updated");

  await page.reload();
  await expect(page.locator("#gallery_plans > li")).toHaveCount(2);
  expect((await titles(page)).sort()).toEqual(["Alfa renovado", "Beta do time"]);

  // The record of the plan keeps both changes, newest first.
  const changes = await request.get(`/team/plans/changes?key=${alfa}`, {
    headers: { authorization: `Bearer ${token}` },
  });
  expect(changes.status()).toBe(200);
  const body = (await changes.json()) as { changes: { action: string }[] };
  expect(body.changes.map((c) => c.action)).toEqual(["update", "load"]);
});

test("an invalid batch leaves the gallery unchanged", async ({ page, request }) => {
  const token = await mintTeamToken(request);
  await pushPlans(request, token, [plan("team-alfa", "Alfa do time")]);

  const bad = plan("team-gama", "Gama do time", {
    blocks: [{ template: TEMPLATE_KEY, day: 1, position: 1, duration_minutes: 7 }],
  });
  const response = await request.put("/team/content", {
    headers: { authorization: `Bearer ${token}` },
    data: { plans: [plan("team-beta", "Beta do time"), bad] },
  });
  expect(response.status()).toBe(422);
  const body = (await response.json()) as { errors: { key: string; code: string }[] };
  expect(body.errors.some((e) => e.key === "team-gama" && e.code === "duration_invalid")).toBe(true);

  await signInFresh(page);
  await page.goto("/gallery");
  await expect(page.locator("#gallery_plans > li")).toHaveCount(1);
  expect(await titles(page)).toEqual(["Alfa do time"]);
});

test("revoked and missing tokens get 401 and change nothing", async ({ page, request }) => {
  const token = await mintTeamToken(request);
  const revoked = await request.post("/__test__/team/identities/revoke", { data: { token } });
  expect(revoked.status()).toBe(204);

  for (const headers of [{ authorization: `Bearer ${token}` }, {}]) {
    const response = await request.put("/team/content", {
      headers,
      data: { plans: [plan("team-intruso", "Intruso")] },
    });
    expect(response.status()).toBe(401);
    expect(await response.json()).toEqual({ error: "unauthorized" });
  }

  await signInFresh(page);
  await page.goto("/gallery");
  await expect(page.locator("#gallery-empty")).toBeVisible();
  await expect(page.locator("#gallery_plans > li")).toHaveCount(0);
});
