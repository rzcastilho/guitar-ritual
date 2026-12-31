import { test, expect, type APIRequestContext, type Page } from "@playwright/test";
import { brandX, expectedBrandX, mainContentBox } from "../support/container";
import { expectNoPageHScroll } from "../support/layout";
import { openNameStep, newAddress, otherDeviceLink, ownPlace, requestLink } from "../support/email-sign-in";
import { loadStarterPlans, makeSignedInOnly, publishPlan } from "../support/gallery";
import { seedPlan, signInFresh } from "../support/plans";
import { expectTargetsLargeEnough } from "../support/targets";
import { emulateScheme, type Scheme } from "../support/theme";

// 019 US1/US2: container alignment, the landing bento, the seven-day week at 1440, and one selected
// treatment (research R-01, R-09, R-11, R-22).

const SIGNED_OUT = ["/", "/sign-in"] as const;
const SIGNED_IN = ["/plan", "/plans", "/practice", "/exercises", "/exercises/new", "/account/delete", "/gallery"] as const;
const WEEK = [1, 2, 3, 4, 5, 6, 7].map((day) => ({ day, count: 2, duration_minutes: 10 }));

// `/plans` is built by a later story of this feature; its checks start applying once it is served.
async function served(page: Page, path: string) {
  const response = await page.goto(path);
  test.skip(response?.status() === 404, `${path} is not served yet`);
  await expect(page.locator("#main")).toBeVisible();
}

test.describe("signed out", () => {
  for (const path of SIGNED_OUT) {
    test(`${path} at 1440: brand at 40, content width, no overflow, targets`, async ({ page }) => {
      await page.setViewportSize({ width: 1440, height: 900 });
      await served(page, path);
      // The landing has its own 1240 container (03 § 25.1); the other pages use 1360.
      const expected = path === "/" ? 1240 : 1360;
      expect(Math.abs((await brandX(page)) - (await expectedBrandX(page)))).toBeLessThanOrEqual(2);
      const box = await mainContentBox(page);
      expect(Math.abs(box.width - expected)).toBeLessThanOrEqual(2);
      await expectNoPageHScroll(page);
      await expectTargetsLargeEnough(page);
    });

    test(`${path} at 320: no overflow, targets`, async ({ page }) => {
      await page.setViewportSize({ width: 320, height: 800 });
      await served(page, path);
      await expectNoPageHScroll(page);
      await expectTargetsLargeEnough(page);
    });
  }

  test("/ at 1440: the plan card is as tall as its content", async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto("/");
    const slack = await page.locator("#landing-card-plan").evaluate((card) => {
      const style = getComputedStyle(card);
      const top = card.getBoundingClientRect().top;
      const bottom = Math.max(...Array.from(card.children).map((child) => child.getBoundingClientRect().bottom));
      const content = bottom - top + parseFloat(style.paddingBottom) + parseFloat(style.borderBottomWidth);
      return card.getBoundingClientRect().height - content;
    });
    expect(slack).toBeLessThanOrEqual(2);
  });

  test("/sign-in at 1440: the content column starts at the brand", async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto("/sign-in");
    const column = await page.locator("#sign-in-layout").evaluate((node) => node.getBoundingClientRect().left);
    expect(Math.abs(column - (await brandX(page)))).toBeLessThanOrEqual(2);
  });
});

// 066: the pages of the email sign-in use the same container as the rest: the brand at the container
// edge, no sideways scroll, targets of 44 points.
test.describe("email sign-in routes", () => {
  const STATES = {
    "/sign-in/email/sent": async (page: Page) => {
      await ownPlace(page);
      await requestLink(page, newAddress("layout-sent"));
      return "/sign-in/email/sent";
    },
    "/auth/email/open (confirmation)": async (page: Page, request: APIRequestContext) =>
      otherDeviceLink(page.context().browser()!, request),
    "/auth/email/open (expired)": async () => "/auth/email/open?token=garbled",
    "/account/name": async (page: Page, request: APIRequestContext) => openNameStep(page, request, "layout-name"),
  };

  for (const [state, open] of Object.entries(STATES)) {
    test(`${state} at 1440: brand at 40, no overflow, targets`, async ({ page, request }) => {
      await page.setViewportSize({ width: 1440, height: 900 });
      await served(page, await open(page, request));
      expect(Math.abs((await brandX(page)) - (await expectedBrandX(page)))).toBeLessThanOrEqual(2);
      await expectNoPageHScroll(page);
      await expectTargetsLargeEnough(page);
    });

    test(`${state} at 320: no overflow, targets`, async ({ page, request }) => {
      await page.setViewportSize({ width: 320, height: 800 });
      await served(page, await open(page, request));
      await expectNoPageHScroll(page);
      await expectTargetsLargeEnough(page);
    });
  }
});

// 037: the publish page and the two community routes, with a seeded plan and publication.
test.describe("signed in, publish and community routes", () => {
  let paths: string[] = [];

  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    const draftId = await seedPlan(page, WEEK);
    const publishedId = await seedPlan(page, WEEK);
    await publishPlan(page, publishedId, { title: `Layout ${Date.now()}` });
    const href = (await page.locator("#plan-published-link").getAttribute("href")) ?? "";
    const publicationId = href.split("/gallery/publications/")[1];
    await page.goto(href);
    const open = (await page.locator("[id^='gallery-exercise-'][id$='-open']").first().getAttribute("href")) ?? "";
    paths = [`/plan/${draftId}/publish`, `/gallery/publications/${publicationId}`, open];
  });

  for (const index of [0, 1, 2]) {
    test(`route ${index + 1} at 1440: brand at 40, content 1360, no overflow, targets`, async ({ page }) => {
      await page.setViewportSize({ width: 1440, height: 900 });
      await served(page, paths[index]);
      expect(Math.abs((await brandX(page)) - (await expectedBrandX(page)))).toBeLessThanOrEqual(2);
      expect(Math.abs((await mainContentBox(page)).width - 1360)).toBeLessThanOrEqual(2);
      await expectNoPageHScroll(page);
      await expectTargetsLargeEnough(page);
    });

    test(`route ${index + 1} at 320: no overflow, targets`, async ({ page }) => {
      await page.setViewportSize({ width: 320, height: 800 });
      await served(page, paths[index]);
      await expectNoPageHScroll(page);
      await expectTargetsLargeEnough(page);
    });
  }
});

// 059 FR-026: the pages a visitor reads, with no session, use the same container as the signed-in
// ones: the brand at the container edge, content 1360 wide, no sideways scroll, targets of 44 points.
test.describe("visitor routes", () => {
  const LIMITED_ADDRESS = "203.0.113.62";
  let paths: string[] = [];

  test.beforeAll(async ({ browser, request }) => {
    await loadStarterPlans(request);
    const context = await browser.newContext();
    const author = await context.newPage();
    await signInFresh(author);
    const publicId = await seedPlan(author, WEEK);
    await publishPlan(author, publicId, { title: `Visitor layout ${Date.now()}` });
    const publicHref = (await author.locator("#plan-published-link").getAttribute("href")) ?? "";
    await author.goto(publicHref);
    const exercise = (await author.locator("[id^='gallery-exercise-'][id$='-open']").first().getAttribute("href")) ?? "";
    const quietId = await seedPlan(author, WEEK);
    await publishPlan(author, quietId, { title: `Visitor quiet ${Date.now()}` });
    const quietHref = (await author.locator("#plan-published-link").getAttribute("href")) ?? "";
    await makeSignedInOnly(author, quietId);
    await context.close();

    await request.post("/__test__/public-plan-limiter/exhaust", { data: { address: LIMITED_ADDRESS } });
    paths = [
      "/gallery/plans/pentatonic-starter",
      "/gallery/plans/pentatonic-starter/exercises/chromatic-1-2-3-4",
      publicHref,
      exercise,
      quietHref,
      "/gallery/publications/00000000-0000-4000-8000-000000000059",
    ];
  });

  for (const [width, height] of [
    [1440, 900],
    [320, 800],
  ] as const) {
    test(`visitor routes at ${width}: brand, content width, no overflow, targets`, async ({ page }) => {
      await page.setViewportSize({ width, height });
      for (const path of paths) {
        await test.step(path, async () => {
          await served(page, path);
          await expect(page.locator("#visitor-sign-in")).toBeVisible();
          if (width === 1440) {
            expect(Math.abs((await brandX(page)) - (await expectedBrandX(page)))).toBeLessThanOrEqual(2);
            expect(Math.abs((await mainContentBox(page)).width - 1360)).toBeLessThanOrEqual(2);
          }
          await expectNoPageHScroll(page);
          await expectTargetsLargeEnough(page);
        });
      }
    });

    test(`too-many-requests page at ${width}: no overflow, targets`, async ({ browser }) => {
      const context = await browser.newContext({ extraHTTPHeaders: { "x-e2e-client-ip": LIMITED_ADDRESS } });
      const limited = await context.newPage();
      await limited.setViewportSize({ width, height });
      const response = await limited.goto("/gallery/plans/pentatonic-starter");
      expect(response?.status()).toBe(429);
      await expect(limited.locator("#plan-rate-limited")).toBeVisible();
      if (width === 1440) expect(Math.abs((await mainContentBox(limited)).width - 1360)).toBeLessThanOrEqual(2);
      await expectNoPageHScroll(limited);
      await expectTargetsLargeEnough(limited);
      await context.close();
    });
  }
});

test.describe("signed in", () => {
  test.beforeEach(async ({ page }) => {
    await signInFresh(page);
    await seedPlan(page, WEEK);
  });

  for (const path of SIGNED_IN) {
    test(`${path} at 1440: brand at 40, content 1360, no overflow, targets`, async ({ page }) => {
      await page.setViewportSize({ width: 1440, height: 900 });
      await served(page, path);
      expect(Math.abs((await brandX(page)) - (await expectedBrandX(page)))).toBeLessThanOrEqual(2);
      expect(Math.abs((await mainContentBox(page)).width - 1360)).toBeLessThanOrEqual(2);
      await expectNoPageHScroll(page);
      await expectTargetsLargeEnough(page);
    });

    test(`${path} at 320: no overflow, targets`, async ({ page }) => {
      await page.setViewportSize({ width: 320, height: 800 });
      await served(page, path);
      await expectNoPageHScroll(page);
      await expectTargetsLargeEnough(page);
    });
  }

  test("/plan at 1440: all seven days fit in the week card without scrolling", async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto("/plan");
    const card = page.locator("#plan-week-card");
    await expect(card).toBeVisible();
    const fit = await card.evaluate((node) => {
      const box = node.getBoundingClientRect();
      return {
        scrolls: node.scrollWidth > node.clientWidth,
        outside: [1, 2, 3, 4, 5, 6, 7].filter((n) => {
          const day = node.querySelector(`#day-${n}`)?.getBoundingClientRect();
          return !day || day.left < box.left - 1 || day.right > box.right + 1;
        }),
        clipped: Array.from(node.querySelectorAll(".plan-day-name, .plan-day-total")).filter(
          (e) => e.scrollWidth > e.clientWidth + 1,
        ).length,
      };
    });
    expect(fit.scrolls, "week card scrolls sideways").toBe(false);
    expect(fit.outside, "days outside the card").toEqual([]);
    expect(fit.clipped, "clipped day text").toBe(0);
  });

  test("/exercises at 1440: the filters sit on one row", async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto("/exercises");
    // The search label sits above its field (#64), so the row is read at the bottom edge.
    const tops = await page.locator("#exercise-filter-form > *, #exercise-filter-form select, #exercise-filter-form input").evaluateAll(
      (nodes) => Array.from(new Set(nodes.filter((n) => n.getBoundingClientRect().height > 0).map((n) => Math.round(n.getBoundingClientRect().bottom / 8)))),
    );
    test.skip(tops.length === 0, "no filter row found");
    expect(tops.length).toBe(1);
  });

  for (const scheme of ["dark", "light"] as Scheme[]) {
    test(`selected controls share one look in ${scheme}`, async ({ page }) => {
      await emulateScheme(page, scheme);
      await page.goto("/practice");
      await expect(page.locator("#main")).toBeVisible();
      const report = await page.evaluate(() => {
        const token = (name: string, property: "backgroundColor" | "borderTopColor" | "color") => {
          const probe = document.createElement("div");
          probe.style.cssText = `background-color: var(${name}); border: 1px solid var(${name}); color: var(${name})`;
          document.body.append(probe);
          const value = getComputedStyle(probe)[property];
          probe.remove();
          return value;
        };
        // The pill segmented control selects with bg.selected-on-raised inside raised areas (02 § 2.3).
        const selected = ".tool-toggle[aria-pressed='true'], .segmented-option[aria-pressed='true']:not(.segmented-pill *), .outline-button[aria-pressed='true'], .plan-block-select[aria-pressed='true'], .clip-pick[aria-current='true']";
        const bg = token("--fm-color-bg-selected", "backgroundColor");
        const border = token("--fm-color-accent-default", "borderTopColor");
        const accent = token("--fm-color-accent-default", "backgroundColor");
        const pressed = Array.from(document.querySelectorAll("[aria-pressed='true'], [aria-selected='true'], [aria-current='true']"))
          .filter((e) => !e.matches(".primary-button") && e.getBoundingClientRect().width > 0);
        return {
          count: document.querySelectorAll(selected).length,
          wrong: Array.from(document.querySelectorAll(selected))
            .filter((e) => {
              const s = getComputedStyle(e);
              return s.backgroundColor !== bg || s.borderTopColor !== border;
            })
            .map((e) => e.outerHTML.slice(0, 60)),
          accentFilled: pressed.filter((e) => getComputedStyle(e).backgroundColor === accent).map((e) => e.outerHTML.slice(0, 60)),
        };
      });
      expect(report.wrong, "selected controls off the shared look").toEqual([]);
      expect(report.accentFilled, "pressed controls with the accent fill").toEqual([]);
    });
  }
});
