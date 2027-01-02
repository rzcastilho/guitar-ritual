import { test, expect, type Page } from "@playwright/test";
import { expectNoPageHScroll } from "../support/layout";
import { seedPlan, seedTempoEntries, signInFresh } from "../support/practice";

// 035 export my data: the file a signed-in user downloads from the account menu.

type Doc = { format_version: number; exercises: unknown[]; plans: { active: boolean; blocks: unknown[] }[]; tempo_log: unknown[]; sessions: unknown[] };

async function seed(page: Page) {
  await seedPlan(page, [
    { day: 1, count: 2, duration_minutes: 10, notes: "Foco no polegar" },
    { day: 3, count: 1, duration_minutes: 15 },
  ]);
  await seedTempoEntries(page, [
    { exercise_name: "Seeded exercise 1", bpm: 80 },
    { exercise_name: "Seeded exercise 1", bpm: 90 },
  ]);
}

test("US1: the account menu leads to a one-click download with everything the user owns", async ({ page }) => {
  await signInFresh(page);
  await seed(page);
  await page.goto("/plan");

  // Interaction 1: open the menu. 2: choose the entry. 3: press the one button.
  await page.locator("#account-menu-trigger").click();
  await page.locator("#account-export-link").click();
  await expect(page.locator("#data-export-title")).toBeVisible();
  await expect(page.locator("#data-export-excludes-recordings")).toBeVisible();

  const [download] = await Promise.all([page.waitForEvent("download"), page.locator("#data-export-submit").click()]);
  expect(download.suggestedFilename()).toMatch(/^fretmonk-data-\d{4}-\d{2}-\d{2}\.json$/);

  const text = await (await import("node:fs/promises")).readFile((await download.path())!, "utf8");
  const doc = JSON.parse(text) as Doc;

  expect(Object.keys(doc)).toEqual(["format_version", "generated_at", "account", "exercises", "plans", "publications", "tempo_log", "sessions", "billing"]);
  expect(doc.format_version).toBe(3);
  expect(doc.exercises.length).toBeGreaterThanOrEqual(1);
  expect(doc.plans.length).toBeGreaterThanOrEqual(1);
  expect(doc.plans[0].blocks.length).toBe(3);
  expect(doc.tempo_log.length).toBe(2);
  expect(text).toContain("Foco no polegar");

  await expect(page.locator("#data-export-form")).toHaveAttribute("data-export-state", "idle");
});

for (const width of [320, 1440]) {
  test(`US1: the export screen fits ${width} wide with 44-point targets and one accent control`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signInFresh(page);
    await page.goto("/account/export");
    await expect(page.locator("#data-export-title")).toBeVisible();
    await expectNoPageHScroll(page);

    for (const selector of ["#data-export-submit", "#account-menu-trigger"]) {
      const box = await page.locator(selector).boundingBox();
      expect(box, selector).not.toBeNull();
      expect(box!.height, `${selector} height`).toBeGreaterThanOrEqual(44);
    }

    const accentFills = await page.locator("main .primary-button").count();
    expect(accentFills, "one accent-filled control").toBe(1);
  });
}

async function downloadText(page: Page): Promise<string> {
  await page.goto("/account/export");
  const [download] = await Promise.all([page.waitForEvent("download"), page.locator("#data-export-submit").click()]);
  return (await import("node:fs/promises")).readFile((await download.path())!, "utf8");
}

test("US4: each user's file holds only their own data, and signed-out access goes to sign in", async ({ browser }) => {
  const a = await (await browser.newContext()).newPage();
  const b = await (await browser.newContext()).newPage();

  await signInFresh(a);
  await seedPlan(a, [{ day: 1, count: 1, duration_minutes: 10, notes: "Segredo da pessoa A" }]);
  await signInFresh(b);
  await seedPlan(b, [{ day: 2, count: 1, duration_minutes: 10, notes: "Segredo da pessoa B" }]);

  const fileA = await downloadText(a);
  const fileB = await downloadText(b);

  expect(fileA).toContain("Segredo da pessoa A");
  expect(fileA).not.toContain("Segredo da pessoa B");
  expect(fileB).toContain("Segredo da pessoa B");
  expect(fileB).not.toContain("Segredo da pessoa A");
  expect(JSON.parse(fileA).account.email).not.toEqual(JSON.parse(fileB).account.email);

  const visitor = await (await browser.newContext()).newPage();
  await visitor.goto("/account/export");
  await expect(visitor).toHaveURL(/\/sign-in\?return_to=%2Faccount%2Fexport$/);
  await expect(visitor.locator("#data-export-submit")).toHaveCount(0);

  await a.context().close();
  await b.context().close();
  await visitor.context().close();
});

test("US2: an account with nothing of its own downloads a valid file with four empty sections", async ({ page }) => {
  await signInFresh(page);

  const doc = JSON.parse(await downloadText(page)) as Doc;

  expect(Object.keys(doc)).toEqual(["format_version", "generated_at", "account", "exercises", "plans", "publications", "tempo_log", "sessions", "billing"]);
  expect(doc.exercises).toEqual([]);
  expect(doc.plans).toEqual([]);
  expect(doc.tempo_log).toEqual([]);
  expect(doc.sessions).toEqual([]);
  await expect(page.locator("#data-export-error")).toBeHidden();
  await expect(page.locator("#data-export-form")).toHaveAttribute("data-export-state", "idle");
});

async function armExport(page: Page, seam: "fail-next-export" | "delay-next-export", query = "") {
  const csrf = await page.locator("meta[name='csrf-token']").getAttribute("content");
  const response = await page.request.post(`/__test__/account/${seam}${query}`, { form: { _csrf_token: csrf ?? "" } });
  expect(response.status()).toBeLessThan(300);
}

test("US3: a failed export says so in plain words and the retry downloads the file", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/account/export");
  await armExport(page, "fail-next-export");

  await page.locator("#data-export-submit").click();
  await expect(page.locator("#data-export-error")).toBeVisible();
  await expect(page.locator("#data-export-error")).toHaveAttribute("role", "alert");
  await expect(page.locator("#data-export-form")).toHaveAttribute("data-export-state", "failed");
  await expect(page.locator("#data-export-submit")).toBeEnabled();

  const [download] = await Promise.all([page.waitForEvent("download"), page.locator("#data-export-retry").click()]);
  expect(download.suggestedFilename()).toMatch(/^fretmonk-data-\d{4}-\d{2}-\d{2}\.json$/);
  await expect(page.locator("#data-export-error")).toBeHidden();
  await expect(page.locator("#data-export-form")).toHaveAttribute("data-export-state", "idle");
});

test("US3: a double click while the file is prepared yields exactly one download", async ({ page }) => {
  await signInFresh(page);
  await page.goto("/account/export");
  await armExport(page, "delay-next-export", "?ms=1500");

  let downloads = 0;
  page.on("download", () => (downloads += 1));

  const submit = page.locator("#data-export-submit");
  await submit.click();
  await expect(page.locator("#data-export-busy")).toBeVisible();
  await submit.click({ force: true });

  await expect(page.locator("#data-export-form")).toHaveAttribute("data-export-state", "idle", { timeout: 10_000 });
  expect(downloads).toBe(1);
});

test("US3: offline disables the action and shows the notice; back online restores it", async ({ page, context }) => {
  await signInFresh(page);
  await page.goto("/account/export");
  // The hook mounts when the LiveView connects; offline events before that are missed.
  await expect(page.locator(".phx-connected")).toBeVisible();

  await context.setOffline(true);
  await expect(page.locator("#data-export-offline")).toBeVisible();
  await expect(page.locator("#data-export-submit")).toBeDisabled();

  await context.setOffline(false);
  await expect(page.locator("#data-export-offline")).toBeHidden();
  await expect(page.locator("#data-export-submit")).toBeEnabled();
});

// 053 SC-009: the export reports every active plan as active, and only those.
test("US5: two active plans and one inactive plan export exactly two as active", async ({ page }) => {
  await signInFresh(page);
  await seedPlan(page, [], { name: "One" });
  await seedPlan(page, [], { name: "Two", active: true });
  await seedPlan(page, [], { name: "Three", active: false });

  const doc = JSON.parse(await downloadText(page)) as Doc;

  expect(doc.plans.length).toBe(3);
  expect(doc.plans.filter((plan) => plan.active).length).toBe(2);
});
