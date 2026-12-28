import { test, expect, type Page } from "@playwright/test";
import {
  fillConsent,
  openConsent,
  signIn,
  dismissWelcome,
} from "../support/auth";
import {
  deleteAllPlans,
  loadStarterPlans,
  publishPlan,
  sendReport,
} from "../support/gallery";
import { seedPlan } from "../support/plans";

// 059 US2 and US5: a visitor who wants a copy or to report a plan signs in and comes back to the same plan page, where the
// copy action waits; nothing is copied by the sign-in. Gallery data is global, so run serially.
test.describe.configure({ mode: "serial" });
test.use({ locale: "en-US" });

const PLAN = "/gallery/plans/pentatonic-starter";

test.beforeEach(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
});

function persona(tag: string) {
  const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  return {
    sub: `${tag}-${id}`,
    email: `${tag}-${id}@example.com`,
    name: "Rita Retorno",
  };
}

async function visitorCopy(page: Page, path = PLAN) {
  await page.goto(path);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#visitor-copy").click();
  await expect(page).toHaveURL(/\/sign-in\?return_to=/);
}

async function consentAndReturn(
  page: Page,
  who: ReturnType<typeof persona>,
  destination: RegExp,
) {
  const [popup] = await Promise.all([
    page.waitForEvent("popup"),
    page.locator("#google-sign-in").click(),
  ]);
  await expect(popup.locator("#simulated-google-form")).toBeVisible();
  await fillConsent(popup, who);
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(destination);
  await dismissWelcome(page);
}

test("a new account returns to the same plan with the copy action, and nothing is copied", async ({
  page,
}) => {
  await visitorCopy(page, `${PLAN}?level=beginner`);
  await consentAndReturn(
    page,
    persona("return-new"),
    /\/gallery\/plans\/pentatonic-starter\?level=beginner$/,
  );

  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await expect(page.locator("#gallery-copy")).toBeVisible();
  await expect(page.locator("#visitor-copy, #visitor-sign-in")).toHaveCount(0);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li")).toHaveCount(0);
});

test("finishing the copy after the return puts the plan in the account", async ({
  page,
}) => {
  await visitorCopy(page);
  await consentAndReturn(
    page,
    persona("return-copy"),
    /\/gallery\/plans\/pentatonic-starter$/,
  );

  await page.locator("#gallery-copy").click();
  await expect(page.locator("#gallery-copy-question")).toBeVisible();
  await page.locator("#gallery-copy-yes").click();
  await expect(page).toHaveURL(/\/practice$/);

  await page.goto("/plans");
  await expect(page.locator("#plans-list > li")).toHaveCount(1);
});

test("an existing account returns to the same plan page", async ({
  browser,
  page,
}) => {
  const who = persona("return-existing");

  const first = await browser.newContext({ locale: "en-US" });
  await signIn(await first.newPage(), who);
  await first.close();

  await visitorCopy(page);
  await consentAndReturn(page, who, /\/gallery\/plans\/pentatonic-starter$/);
  await expect(page.locator("#gallery-copy")).toBeVisible();
});

test("abandoning the sign-in leaves the plan readable", async ({ page }) => {
  await visitorCopy(page);
  const popup = await openConsent(page, page.url());
  await popup.close();

  await page.goBack();
  await expect(page).toHaveURL(/\/gallery\/plans\/pentatonic-starter$/);
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await expect(page.locator("#visitor-copy")).toBeVisible();
});

test("a return_to outside the product ends at the plan", async ({ page }) => {
  const popup = await openConsent(
    page,
    `/sign-in?return_to=${encodeURIComponent("https://evil.example/steal")}`,
  );
  await fillConsent(popup, persona("return-evil"));
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(/\/plan$/);
  expect(new URL(page.url()).origin).not.toContain("evil.example");
});

// 059 US5: a visitor reports a community plan by signing in first; the existing report flow
// then applies on the same page, and a second attempt is refused as today.
test("a visitor who reports a community plan signs in, returns and files the report once", async ({
  browser,
  page,
}) => {
  const title = `Report return ${Date.now()}`;
  const authorContext = await browser.newContext({ locale: "en-US" });
  const author = await authorContext.newPage();
  await signIn(author, persona("report-author"));
  const planId = await seedPlan(author, [{ day: 1, count: 2, duration_minutes: 20 }]);
  await publishPlan(author, planId, { title });
  const href =
    (await author.locator("#plan-published-link").getAttribute("href")) ?? "";
  expect(href).toMatch(/\/gallery\/publications\//);
  await authorContext.close();

  await page.goto(href);
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#gallery-report-button, #report-panel")).toHaveCount(0);
  await page.locator("#visitor-report").click();
  await expect(page).toHaveURL(/\/sign-in\?return_to=/);

  await consentAndReturn(
    page,
    persona("report-visitor"),
    /\/gallery\/publications\/[^/?]+$/,
  );
  await expect(page.locator("#gallery-plan-title")).toHaveText(title);
  await expect(page.locator("#visitor-report")).toHaveCount(0);
  await expect(page.locator(".phx-connected").first()).toBeVisible();

  await sendReport(page, { reason: "copyright", comment: "Copied from a book" });
  await expect(page.locator("#report-received")).toBeVisible();
  await expect(page.locator("#gallery-report-sent")).toBeVisible();

  await page.reload();
  await expect(page.locator("#gallery-report-sent")).toBeVisible();
  await expect(page.locator("#gallery-report-button")).toHaveCount(0);
});

test("a team plan offers a visitor no report", async ({ page }) => {
  await page.goto(PLAN);
  await expect(page.locator("#gallery-plan-title")).toBeVisible();
  await expect(page.locator("#visitor-report, #gallery-report-button")).toHaveCount(0);
});

// 060 US4: the gallery list's visitor header offers "Sign in" and "Start free"; both finish on the
// same filtered list, and the signed-in header is the product's own.
async function openFilteredGallery(page: Page) {
  await page.goto("/gallery?level=beginner");
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await expect(page.locator("#gallery_plans > li").first()).toBeVisible();
}

for (const id of ["#visitor-start-free", "#visitor-sign-in"]) {
  test(`${id} from the filtered gallery returns to the same list with today's navigation`, async ({
    page,
  }) => {
    await openFilteredGallery(page);
    await page.locator(id).click();
    await expect(page).toHaveURL(/\/sign-in\?return_to=/);

    await consentAndReturn(
      page,
      persona(`gallery-return${id.slice(9)}`),
      /\/gallery\?level=beginner$/,
    );

    await expect(page.locator("#gallery-heading")).toBeVisible();
    await expect(page.locator("#account-menu")).toBeVisible();
    await expect(page.locator("#visitor-start-free, #visitor-sign-in")).toHaveCount(0);
    await expect(page.locator("#gallery-level-beginner")).toBeChecked();
  });
}

test("abandoning the sign-in from the gallery leaves it readable", async ({ page }) => {
  await page.goto("/gallery");
  await expect(page.locator(".phx-connected").first()).toBeVisible();
  await page.locator("#visitor-start-free").click();
  await expect(page).toHaveURL(/\/sign-in\?return_to=/);

  await page.goBack();
  await expect(page).toHaveURL(/\/gallery$/);
  await expect(page.locator("#gallery-heading")).toBeVisible();
  await expect(page.locator("#visitor-start-free")).toBeVisible();
});

test("a return_to outside the product never leaves it from the gallery's sign-in", async ({
  page,
}) => {
  const popup = await openConsent(
    page,
    `/sign-in?return_to=${encodeURIComponent("https://example.com")}`,
  );
  await fillConsent(popup, persona("gallery-external"));
  await popup.locator("#sim-continue").click();
  await expect(page).toHaveURL(/\/plan$/);
  expect(new URL(page.url()).origin).not.toContain("example.com");
});
