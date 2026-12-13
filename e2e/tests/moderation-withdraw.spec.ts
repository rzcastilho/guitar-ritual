import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import {
  deleteAllPlans,
  loadStarterPlans,
  moderationRecords,
  openGallery,
  publishPlan,
  teamWithdraw,
} from "../support/gallery";
import { seedPlan } from "../support/plans";
import { mintTeamToken } from "../support/templates";

// 040 US1: the team withdraws a publication through the API; it vanishes at once for everyone, a
// copy made earlier is unchanged, repeats are no-ops and the records show who did what and when.
// Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `moderation-${label}-${id}`, email: `moderation-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("withdrawing through /team removes the publication everywhere and leaves one record", async ({ browser, page, request }) => {
  const title = `Moderated ${Date.now()}`;
  const readerContext = await browser.newContext({ locale: "en-US" });
  const reader = await readerContext.newPage();
  const token = await mintTeamToken(request, "Ana (moderation)");

  await signIn(page, persona("a", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: `Plan ${title}` });
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  const publicationId = href.split("/gallery/publications/")[1];

  // The reader finds it and makes a copy before the withdrawal.
  await signIn(reader, persona("b", "Bruno Lima"));
  await openGallery(reader, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(reader.locator("#gallery_plans > li")).toHaveCount(1);
  await reader.locator("#gallery_plans > li a").click();
  await reader.locator("#gallery-copy").click();
  await reader.locator("#gallery-copy-not-now").click();
  await expect(reader).toHaveURL(/\/plan\/[0-9a-f-]+$/);
  const copyUrl = reader.url();
  await expect(reader.locator("#plan-heading")).toHaveText(title);

  const result = await teamWithdraw(request, token, publicationId, "copyright, request received");
  expect(result.outcome).toBe("changed");
  expect(result.prior_state).toBe("published");
  expect(result.publication).toEqual({ id: publicationId, state: "withdrawn_by_team" });

  // List, search, filters, detail and copy no longer serve it.
  await openGallery(reader, `?source=community&q=${encodeURIComponent(title)}`);
  await expect(reader.locator("#gallery_plans > li")).toHaveCount(0);
  await openGallery(reader, "?source=community&level=beginner");
  await expect(reader.locator("#gallery_plans")).not.toContainText(title);
  await reader.goto(href);
  await expect(reader.locator("#gallery-unavailable")).toBeVisible();

  // The copy made earlier is the reader's own and still opens unchanged.
  await reader.goto(copyUrl);
  await expect(reader.locator("#plan-heading")).toHaveText(title);

  // The author's publication is no longer published.
  await page.goto(`/plan/${planId}`);
  await expect(page.locator("#plan-published")).toHaveCount(0);

  // A repeat is a no-op; each call is recorded.
  const repeat = await teamWithdraw(request, token, publicationId);
  expect(repeat.outcome).toBe("no_change");
  expect(repeat.prior_state).toBe("withdrawn_by_team");

  const records = await moderationRecords(request, token, publicationId);
  expect(records).toHaveLength(2);
  expect(records[1]).toMatchObject({
    id: result.record_id,
    action: "withdraw",
    outcome: "changed",
    identity_label: "Ana (moderation)",
    publication_id: publicationId,
    prior_state: "published",
    resulting_state: "withdrawn_by_team",
    reason: "copyright, request received",
  });
  expect(records[1].occurred_at).toMatch(/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{6}Z$/);
  expect(records[0]).toMatchObject({ id: repeat.record_id, outcome: "no_change" });

  await readerContext.close();
});
