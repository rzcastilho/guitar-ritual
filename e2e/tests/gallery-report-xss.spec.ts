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
} from "../support/gallery";
import { seedPlan } from "../support/plans";

// 039: markup in the comment is inert in the form and travels as plain text in the forwarded JSON.
// The channel and the gallery are global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

const MARKUP = `<img src=x onerror="window.__xss=1"><script>window.__xss=1</script><b>bold</b>`;

function persona(label: string, name: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return { sub: `report-xss-${label}-${id}`, email: `report-xss-${label}-${id}@example.com`, name };
}

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
  await resetReportChannel(request);
});

test("markup in the comment stays text in the form, after a refused send and in the delivery", async ({
  browser,
  page,
  request,
}) => {
  const title = `Markup week ${Date.now()}`;
  const authorContext = await browser.newContext({ locale: "en-US" });
  const author = await authorContext.newPage();
  await signIn(author, persona("a", "Ana Souza"));
  const planId = await seedPlan(author, [{ day: 1, count: 2, duration_minutes: 20 }]);
  await publishPlan(author, planId, { title });

  await signIn(page, persona("b", "Bruno Lima"));
  await openGallery(page, `?source=community&q=${encodeURIComponent(title)}`);
  await page.locator("#gallery_plans > li a").click();
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  const publicationId = new URL(page.url()).pathname.split("/").pop() as string;

  await page.locator("#gallery-report-button").click();
  await expect(page.locator("#report-panel")).toBeVisible();
  await page.locator("#report-comment").fill(MARKUP);

  // Refused (no reason): the markup is shown back as text, nothing is injected.
  await page.locator("#report-send").click();
  await expect(page.locator("#report-reason-error")).toBeVisible();
  await expect(page.locator("#report-comment")).toHaveValue(MARKUP);
  await expect(page.locator("#report-panel img, #report-panel script, #report-panel b")).toHaveCount(0);
  expect(await page.evaluate(() => (window as unknown as { __xss?: number }).__xss)).toBeUndefined();

  await page.locator("label.chip:has(#report-reason-other)").click();
  await page.locator("#report-send").click();
  await expect(page.locator("#report-received")).toBeVisible();
  expect(await page.evaluate(() => (window as unknown as { __xss?: number }).__xss)).toBeUndefined();

  // The forwarded JSON carries the exact text, declared as plain text.
  await expect.poll(async () => (await reportDeliveries(request, publicationId)).length).toBe(1);
  const [delivery] = await reportDeliveries(request, publicationId);
  expect(delivery.comment).toEqual({ content_type: "text/plain", text: MARKUP });

  await authorContext.close();
});
