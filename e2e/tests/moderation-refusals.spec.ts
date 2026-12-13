import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import {
  deleteAllPlans,
  loadStarterPlans,
  moderationRecords,
  publishPlan,
  teamWithdraw,
} from "../support/gallery";
import { seedPlan } from "../support/plans";
import { mintTeamToken } from "../support/templates";

// 040 US4: every refused moderation call answers the same 401, changes nothing and leaves one
// anonymous record of the kind of refusal. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

test("refused calls are identical to the caller and each leaves one anonymous record", async ({ page, request }) => {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const title = `Refused ${id}`;
  const token = await mintTeamToken(request, "Ana (moderation)");
  const revokedToken = await mintTeamToken(request, "Bruno (moderation)");

  await signIn(page, { sub: `refusals-${id}`, email: `refusals-${id}@example.com`, name: "Ana Souza" });
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }], { name: `Plan ${title}` });
  await publishPlan(page, planId, { title });
  const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
  const publicationId = href.split("/gallery/publications/")[1];

  // An earlier record of the identity that is revoked afterwards.
  await teamWithdraw(request, revokedToken, publicationId, "first");
  const revoke = await request.post("/__test__/team/identities/revoke", { data: { token: revokedToken } });
  expect(revoke.status()).toBe(204);
  const before = await moderationRecords(request, token, publicationId);
  expect(before).toHaveLength(1);

  const url = `/team/publications/${publicationId}/withdraw`;
  const attempts: { label: string; kind: string; send: () => Promise<{ status(): number; text(): Promise<string> }> }[] = [
    // `page.request` carries the signed-in session cookie; the route must ignore it.
    { label: "session cookie only", kind: "missing_credential", send: () => page.request.post(url, { data: {} }) },
    { label: "no header", kind: "missing_credential", send: () => request.post(url, { data: {} }) },
    {
      label: "bogus token",
      kind: "invalid_credential",
      send: () => request.post(url, { headers: { authorization: "Bearer grt_bogus" }, data: {} }),
    },
    {
      label: "revoked token",
      kind: "revoked_credential",
      send: () => request.post(url, { headers: { authorization: `Bearer ${revokedToken}` }, data: {} }),
    },
  ];

  for (const attempt of attempts) {
    const response = await attempt.send();
    expect(response.status(), attempt.label).toBe(401);
    expect(JSON.parse(await response.text()), attempt.label).toEqual({ error: "unauthorized" });
  }

  // The publication is unchanged by the refusals (only the first, valid call withdrew it).
  const records = await moderationRecords(request, token, publicationId);
  expect(records).toHaveLength(before.length + attempts.length);

  const refused = records.slice(0, attempts.length).reverse();
  attempts.forEach((attempt, index) => {
    expect(refused[index], attempt.label).toMatchObject({
      action: "withdraw",
      outcome: "refused",
      refusal: attempt.kind,
      identity_label: null,
      publication_id: publicationId,
    });
  });

  // No credential bytes in any record, and the revoked identity's earlier row is intact.
  expect(JSON.stringify(records)).not.toContain(revokedToken);
  expect(records[records.length - 1]).toMatchObject({
    action: "withdraw",
    outcome: "changed",
    identity_label: "Bruno (moderation)",
    reason: "first",
  });
});
