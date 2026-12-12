import { test, expect } from "@playwright/test";
import { signIn } from "../support/auth";
import {
  deleteAllPlans,
  loadStarterPlans,
  openGallery,
  publishPlan,
  reportDeliveries,
  resetReportChannel,
  sendReport,
  setReportChannelFailing,
} from "../support/gallery";
import { seedPlan } from "../support/plans";

// 039 US2: every stored report reaches the team channel exactly once, even after an outage.
// The channel and the gallery are global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `report-delivery-${label}-${id}`, email: `report-delivery-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
  await resetReportChannel(request);
});

test.afterEach(async ({ request }) => {
  await setReportChannelFailing(request, false);
});

async function publishAs(browser: import("@playwright/test").Browser, title: string) {
  const context = await browser.newContext({ locale: "en-US" });
  const page = await context.newPage();
  await signIn(page, persona("a", "Ana Souza"));
  const planId = await seedPlan(page, [{ day: 1, count: 2, duration_minutes: 20 }]);
  await publishPlan(page, planId, { title });
  return { context };
}

/** Finds the plan through the community gallery, opens it and returns its publication id. */
async function openByTitle(page: import("@playwright/test").Page, title: string) {
  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await page.locator("#gallery_plans > li a").click();
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  return new URL(page.url()).pathname.split("/").pop() as string;
}

test("a report reaches the team channel with its details", async ({ browser, page, request }) => {
  const title = `Delivered week ${Date.now()}`;
  const { context } = await publishAs(browser, title);

  await signIn(page, persona("b", "Bruno Lima"));
  const publicationId = await openByTitle(page, title);
  await sendReport(page, { reason: "copyright", comment: "Copied from a book" });
  await expect(page.locator("#report-received")).toBeVisible();

  await expect.poll(async () => (await reportDeliveries(request, publicationId)).length).toBe(1);
  const [delivery] = await reportDeliveries(request, publicationId);

  expect(delivery.publication.title).toBe(title);
  expect(delivery.publication.url).toContain(`/gallery/publications/${publicationId}`);
  expect(delivery.author.name).toContain("Ana");
  expect(delivery.reason).toEqual({ code: "copyright", label: "Copyright infringement" });
  expect(delivery.comment).toEqual({ content_type: "text/plain", text: "Copied from a book" });
  expect(delivery.reporter.name).toContain("Bruno");
  expect(delivery.submitted_at).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/);
  expect(JSON.stringify(delivery)).not.toContain("@example.com");

  await context.close();
});

test("with the channel down the reporter sees the same confirmation and the team gets one delivery after recovery", async ({
  browser,
  page,
  request,
}) => {
  const title = `Outage week ${Date.now()}`;
  const { context } = await publishAs(browser, title);
  await setReportChannelFailing(request, true);

  await signIn(page, persona("b", "Bruno Lima"));
  const publicationId = await openByTitle(page, title);
  await sendReport(page, { reason: "other" });
  await expect(page.locator("#report-received")).toBeVisible();
  await expect(page.locator("#gallery-report-sent")).toBeVisible();
  expect(await reportDeliveries(request, publicationId)).toHaveLength(0);

  await setReportChannelFailing(request, false);
  await expect.poll(async () => (await reportDeliveries(request, publicationId)).length, { timeout: 30_000 }).toBe(1);

  const [delivery] = await reportDeliveries(request, publicationId);
  expect(delivery.comment.text).toBe("none");

  // No further resend once delivered.
  await page.waitForTimeout(3_000);
  expect(await reportDeliveries(request, publicationId)).toHaveLength(1);

  await context.close();
});
