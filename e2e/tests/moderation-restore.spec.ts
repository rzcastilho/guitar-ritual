import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import {
  deleteAllPlans,
  editPlanBlock,
  loadStarterPlans,
  moderationRecords,
  openGallery,
  openPublication,
  publishPlan,
  sendReport,
  teamReports,
  teamRestore,
  teamWithdraw,
  withdrawPublication,
} from "../support/gallery";
import { deletePlanTwice, openPlans, seedPlan } from "../support/plans";
import { mintTeamToken } from "../support/templates";

// 040 US3: the team reads a publication's reports (no emails), withdraws and restores it exactly as it
// was; every step is recorded. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `moderation-restore-${label}-${id}`, email: `moderation-restore-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("reports are read as text without emails, then withdraw and restore bring the publication back unchanged", async ({
  browser,
  page,
  request,
}) => {
  const title = `Restorable ${Date.now()}`;
  const reporterContext = await browser.newContext({ locale: "en-US" });
  const reporter = await reporterContext.newPage();
  const token = await mintTeamToken(request, "Ana (restore)");
  const reporterPersona = persona("reporter", "Bruno Lima");

  await signIn(page, persona("author", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: `Plan ${title}` });
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  const publicationId = href.split("/gallery/publications/")[1];

  await signIn(reporter, reporterPersona);
  await openPublication(reporter, publicationId);
  const detailBefore = await reporter.locator("main").innerText();
  await sendReport(reporter, { reason: "copyright", comment: "Copied from <b>my</b> course" });
  await expect(reporter.locator("#gallery-report-sent")).toBeVisible();

  // The team reads the reports: comment as stored text, no email anywhere.
  const read = await teamReports(request, token, publicationId);
  expect(read.publication).toMatchObject({ id: publicationId, state: "published", title });
  expect(read.reports).toHaveLength(1);
  expect(read.reports[0]).toMatchObject({
    reason: "copyright",
    reason_label: "Copyright infringement",
    comment: "Copied from <b>my</b> course",
    reporter: { display_name: "Bruno Lima" },
  });
  expect(JSON.stringify(read)).not.toContain("@example.com");

  await teamWithdraw(request, token, publicationId, "checking the report");
  await page.goto(`/plan/${planId}`);
  await expect(page.locator("#plan-team-withdrawn")).toBeVisible();

  const restored = await teamRestore(request, token, publicationId, "withdrawn by mistake");
  expect(restored).toMatchObject({
    outcome: "changed",
    prior_state: "withdrawn_by_team",
    publication: { id: publicationId, state: "published" },
  });

  // Same publication, same address, same content; the author's notice is gone.
  await openGallery(reporter, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(reporter.locator("#gallery_plans > li")).toHaveCount(1);
  await openPublication(reporter, publicationId);
  await expect(reporter.locator("#gallery-plan-title")).toHaveText(title);
  expect(await reporter.locator("main").innerText()).toContain(detailBefore.split("\n")[0]);

  await page.goto(`/plan/${planId}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#plan-team-withdrawn")).toHaveCount(0);
  await expect(page.locator("#plan-published")).toBeVisible();
  await expect(page.locator("#plan-unpublished-changes")).toHaveCount(0);
  await expect(page.locator("#plan-published-link")).toHaveAttribute("href", `/gallery/publications/${publicationId}`);

  // A repeat restore is a no-op.
  expect((await teamRestore(request, token, publicationId)).outcome).toBe("no_change");

  // Records, newest first: restore (no change), restore, read_reports, withdraw... in that order.
  const records = await moderationRecords(request, token, publicationId);
  expect(records.map((r) => `${r.action}:${r.outcome}`)).toEqual([
    "restore:no_change",
    "restore:changed",
    "withdraw:changed",
    "read_reports:no_change",
  ]);
  expect(records[1]).toMatchObject({
    prior_state: "withdrawn_by_team",
    resulting_state: "published",
    reason: "withdrawn by mistake",
    identity_label: "Ana (restore)",
  });

  await reporterContext.close();
});

test("a plan that changed meanwhile shows Published with Unpublished changes after the restore", async ({ page, request }) => {
  const title = `Changed meanwhile ${Date.now()}`;
  const token = await mintTeamToken(request, "Ana (restore changed)");

  await signIn(page, persona("author", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: `Plan ${title}` });
  await publishPlan(page, planId, { title });
  const publicationId = ((await page.locator("#plan-published-link").getAttribute("href")) ?? "").split("/gallery/publications/")[1];

  await teamWithdraw(request, token, publicationId);
  await editPlanBlock(page, planId, 1);
  await teamRestore(request, token, publicationId);

  await page.goto(`/plan/${planId}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#plan-published")).toBeVisible();
  await expect(page.locator("#plan-unpublished-changes")).toBeVisible();
  await expect(page.locator("#plan-team-withdrawn")).toHaveCount(0);
});

test("a publication the author had withdrawn restores to author-withdrawn, not published", async ({ page, request }) => {
  const title = `Author withdrawn ${Date.now()}`;
  const token = await mintTeamToken(request, "Ana (restore author)");

  await signIn(page, persona("author", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: `Plan ${title}` });
  await publishPlan(page, planId, { title });
  const publicationId = ((await page.locator("#plan-published-link").getAttribute("href")) ?? "").split("/gallery/publications/")[1];

  await withdrawPublication(page, planId);
  const withdrawn = await teamWithdraw(request, token, publicationId);
  expect(withdrawn.prior_state).toBe("withdrawn_by_author");

  const restored = await teamRestore(request, token, publicationId);
  expect(restored).toMatchObject({ outcome: "changed", publication: { state: "withdrawn_by_author" } });

  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(0);
  await page.goto(`/plan/${planId}`);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#plan-team-withdrawn")).toHaveCount(0);
  await expect(page.locator("#plan-published")).toHaveCount(0);
});

test("a publication whose plan was deleted restores to author-withdrawn", async ({ page, request }) => {
  const title = `Plan deleted ${Date.now()}`;
  const token = await mintTeamToken(request, "Ana (restore deleted)");

  await signIn(page, persona("author", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: `Plan ${title}` });
  await publishPlan(page, planId, { title });
  const publicationId = ((await page.locator("#plan-published-link").getAttribute("href")) ?? "").split("/gallery/publications/")[1];
  // Keep a second plan so the first is not the only one when it is deleted.
  await seedPlan(page, [], { name: "Other" });

  await teamWithdraw(request, token, publicationId);
  await openPlans(page);
  await deletePlanTwice(page, page.locator(`#plans-delete-${planId}`));
  await expect(page.locator(`#plans-delete-${planId}`)).toHaveCount(0);

  const restored = await teamRestore(request, token, publicationId);
  expect(restored).toMatchObject({ outcome: "changed", publication: { state: "withdrawn_by_author" } });

  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(page.locator("#gallery_plans > li")).toHaveCount(0);
});
