import { test, expect, type Page } from "@playwright/test";
import {
  keepPlanOnDevice,
  practiceItems,
  sessionsOn,
  todaySaoPaulo,
  todayWeekday,
} from "../support/practice";

// 065 US3: a plan changed on another device is no problem. The offline session runs from the kept
// plan, its facts are accepted on the practiced day, and the newer plan replaces the kept one in
// place (no reload) once no block, metronome, tuner or recorder is running.

test.use({ timezoneId: "America/Sao_Paulo" });

const PLAN = () => [{ day: todayWeekday(), count: 1, duration_minutes: 5, tools: ["metronome"] }];

/** Opens the offline shell on `/practice`. */
async function openOffline(page: Page, view = "session") {
  await page.goto("/practice");
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", view);
}

/** Marks the document, so a reload or navigation shows as a missing mark. */
async function markDocument(page: Page) {
  await page.evaluate(() => ((window as unknown as { __noReload: boolean }).__noReload = true));
}

async function documentKept(page: Page) {
  return page.evaluate(() => (window as unknown as { __noReload?: boolean }).__noReload === true);
}

/** The same account on a second device deletes the plan (two-press delete on "Meus planos"). */
async function deletePlanElsewhere(page: Page, browser: import("@playwright/test").Browser, planId: string) {
  const other = await browser.newContext({
    storageState: await page.context().storageState(),
    timezoneId: "America/Sao_Paulo",
    ignoreHTTPSErrors: true,
    baseURL: test.info().project.use.baseURL,
  });
  const second = await other.newPage();
  await second.goto("/plans");
  await expect(second.locator(".phx-connected").first()).toBeVisible();
  const button = second.locator(`#plans-delete-${planId}`);
  await button.click();
  await expect(button).toHaveAttribute("data-state", "armed");
  await button.click();
  await expect(second.locator(`#plans-delete-${planId}`)).toHaveCount(0);
  await other.close();
}

/** Completes the only block and lands on the summary, with no connection. */
async function finishSessionOffline(page: Page) {
  await page.locator("#practice-complete").click();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "summary");
}

test("facts of a session finished offline land on the right day and the new plan shows with no reload", async ({
  page,
  context,
  browser,
}) => {
  await keepPlanOnDevice(page, PLAN());
  // `keepPlanOnDevice` seeded the plan; find it from the Plans screen's delete button.
  await page.goto("/plans");
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  const planId = (await page.locator("[id^='plans-delete-']:not([id^='plans-delete-hint-'])").first().getAttribute("id"))!.replace(
    "plans-delete-",
    "",
  );
  await page.goto("/practice");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await expect
    .poll(() => page.evaluate(async () => (await caches.keys()).includes("fm-offline-v3")), { timeout: 15_000 })
    .toBe(true);

  await context.setOffline(true);
  await openOffline(page);
  await markDocument(page);
  await finishSessionOffline(page);

  // Meanwhile, on another device the plan is deleted.
  await context.setOffline(false);
  await deletePlanElsewhere(page, browser, planId);
  await context.setOffline(true);
  await context.setOffline(false);

  // The facts are accepted on the day they were made, and the new plan shows in place within 5 s.
  await expect.poll(async () => (await sessionsOn(page, todaySaoPaulo())).length, { timeout: 30_000 }).toBe(1);
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "no_plan", { timeout: 15_000 });
  await expect(page.locator("#practice-plan-from")).toHaveCount(0);
  expect(await documentKept(page)).toBe(true);

  // The finished session is not reopened or moved, and nothing is sent twice.
  await page.waitForTimeout(1_500);
  expect(await sessionsOn(page, todaySaoPaulo())).toHaveLength(1);
});

test("a connection that returns while a block runs changes nothing until it is paused", async ({ page, context, browser }) => {
  await keepPlanOnDevice(page, PLAN());
  await page.goto("/plans");
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  const planId = (await page.locator("[id^='plans-delete-']:not([id^='plans-delete-hint-'])").first().getAttribute("id"))!.replace(
    "plans-delete-",
    "",
  );
  await page.goto("/practice");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await expect
    .poll(() => page.evaluate(async () => (await caches.keys()).includes("fm-offline-v3")), { timeout: 15_000 })
    .toBe(true);

  await context.setOffline(true);
  await openOffline(page);
  await markDocument(page);
  await page.locator("#practice-start").click();
  await expect(page.locator("#practice-pause")).toBeVisible();

  await context.setOffline(false);
  await deletePlanElsewhere(page, browser, planId);
  await context.setOffline(true);
  await context.setOffline(false);

  // The timer keeps running on the plan that was kept.
  await page.waitForTimeout(5_000);
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");
  await expect(page.locator("#practice-pause")).toBeVisible();
  await expect(practiceItems(page)).toHaveCount(1);

  // Idle again: the newer plan replaces it in place.
  await page.locator("#practice-pause").click();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "no_plan", { timeout: 15_000 });
  expect(await documentKept(page)).toBe(true);
});

test("a running metronome keeps the kept plan on screen until it stops", async ({ page, context, browser }) => {
  await keepPlanOnDevice(page, PLAN());
  await page.goto("/plans");
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  const planId = (await page.locator("[id^='plans-delete-']:not([id^='plans-delete-hint-'])").first().getAttribute("id"))!.replace(
    "plans-delete-",
    "",
  );
  await page.goto("/practice");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session");
  await expect
    .poll(() => page.evaluate(async () => (await caches.keys()).includes("fm-offline-v3")), { timeout: 15_000 })
    .toBe(true);

  await context.setOffline(true);
  await openOffline(page);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-metronome-sound", "running");

  await context.setOffline(false);
  await deletePlanElsewhere(page, browser, planId);
  await context.setOffline(true);
  await context.setOffline(false);

  await page.waitForTimeout(5_000);
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "session");
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-metronome-sound", "running");

  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#practice-offline-root")).toHaveAttribute("data-view", "no_plan", { timeout: 15_000 });
});
