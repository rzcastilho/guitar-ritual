import { test, expect, type Page } from "@playwright/test";
import { PLAN_KEY, VISITS, expectConformant, expectTitle, loadVisitFixtures, readConformance, registryRoutes, seedVisitIds, seedVisitIdsFor, type Ids } from "../support/conformance";
import { signIn } from "../support/auth";
import { signInFresh } from "../support/exercises";
import { newAddress, openGoogleAccountPage, ownPlace } from "../support/email-sign-in";
import { addLinkPathFor, newGoogleIdentity, openSignInMethods, requestAddEmail, signInWithGoogle } from "../support/sign-in-methods";
import { placeHeaders } from "../support/sign-in-place";
import { TUESDAY_NOON } from "../support/practice";
import { makeSignedInOnly, publishPlan, sendReport } from "../support/gallery";
import { seedPlan } from "../support/plans";
import { emulateScheme, runningAnimations, type Scheme } from "../support/theme";

// Constitution Principle VIII, rule 2 (issue #59 § N): every route of the `06-screens.md` registry
// passes the runtime conformance audit in both themes at 1440 and 320. It runs in the gallery chain
// because the gallery routes need the starter plans, which are global; the community routes
// need a publication, which seedVisitIds publishes (037).
test.describe.configure({ mode: "default" });


test("every registry route is in the audit", () => {
  const missing = registryRoutes().filter((route) => !(route in VISITS));
  expect(missing, "registry routes the audit does not visit").toEqual([]);
});

test.beforeAll(async ({ request }) => {
  await loadVisitFixtures(request);
});

const SCHEMES: Scheme[] = ["dark", "light"];
const WIDTHS = [1440, 320] as const;

for (const signedIn of [false, true]) {
  test.describe(signedIn ? "signed in" : "signed out", () => {
    let ids: Ids = {
      planId: "",
      exerciseId: "",
      templateKey: "",
      templateId: "",
      publishPlanId: "",
      publishedPlanId: "",
      publicationId: "",
      publicationRef: "",
      teamWithdrawnPlanId: "",
      teamChangedPlanId: "",
    };

    test.beforeEach(async ({ page }) => {
      if (!signedIn) return;
      await signInFresh(page);
      ids = await seedVisitIds(page);
    });

    for (const [route, visit] of Object.entries(VISITS).filter(([, v]) => v.signedIn === signedIn)) {
      test(`${route} conforms in both themes at 1440 and 320`, async ({ page }) => {
        const paths = [await visit.open(page, ids), ...(visit.also?.(ids) ?? [])];
        for (const path of paths) {
          for (const scheme of SCHEMES) {
            await emulateScheme(page, scheme);
            for (const width of WIDTHS) {
              await page.setViewportSize({ width, height: 900 });
              await page.goto(path);
              await expect(page.locator("h1").first()).toBeVisible();
              await visit.prepare?.(page, path, ids);
              await test.step(`${path} ${scheme} ${width}`, () => expectConformant(page, route));
            }
          }
        }
      });
    }
  });
}

// 039: the publication page in the states only another reader reaches: the report panel open and
// the "Report sent" tag with its confirmation. The audit user above is the author, who has no
// report control, so a second signed-in user visits.
test.describe("report states of /gallery/publications/:id", () => {
  test("panel open and Report sent conform in both themes at 1440 and 320", async ({ browser, page }) => {
    await signInFresh(page);
    const ids = await seedVisitIds(page);
    const path = `/gallery/publications/${ids.publicationId}`;

    const readerContext = await browser.newContext();
    const reader = await readerContext.newPage();
    const id = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
    await signIn(reader, { sub: `audit-reader-${id}`, email: `audit-reader-${id}@example.com`, name: "Audit Reader" });

    const route = "/gallery/publications/:id";
    for (const scheme of SCHEMES) {
      await emulateScheme(reader, scheme);
      for (const width of WIDTHS) {
        await reader.setViewportSize({ width, height: 900 });
        await reader.goto(path);
        await expect(reader.locator("#gallery-report-button")).toBeVisible();
        await expect(reader.locator(".phx-connected").first()).toBeVisible();
        await reader.locator("#gallery-report-button").click();
        await expect(reader.locator("#report-panel")).toBeVisible();
        await test.step(`panel open ${scheme} ${width}`, () => expectConformant(reader, route));
      }
    }

    // Send once; then the sent tag and the confirmation are audited in every combination.
    await reader.goto(path);
    await expect(reader.locator(".phx-connected").first()).toBeVisible();
    await sendReport(reader, { reason: "other", comment: "Audit" });
    await expect(reader.locator("#report-received")).toBeVisible();
    for (const scheme of SCHEMES) {
      await emulateScheme(reader, scheme);
      for (const width of WIDTHS) {
        await reader.setViewportSize({ width, height: 900 });
        // No reload here, so let the colour transitions of the scheme switch finish first.
        await expect.poll(() => runningAnimations(reader)).toBe(0);
        await test.step(`report sent (confirmation) ${scheme} ${width}`, () => expectConformant(reader, route));
      }
    }
    await reader.goto(path);
    await expect(reader.locator("#gallery-report-sent")).toBeVisible();
    for (const scheme of SCHEMES) {
      await emulateScheme(reader, scheme);
      for (const width of WIDTHS) {
        await reader.setViewportSize({ width, height: 900 });
        await test.step(`report sent (tag) ${scheme} ${width}`, () => expectConformant(reader, route));
      }
    }

    await readerContext.close();
  });
});

// 059 (SC-008): the visitor states of the Published plan and Gallery exercise screens, with no
// session: a team plan, a public community plan and its exercise, the sign-in-required, not-available
// and too-many-requests states. The too-many-requests visit has its own `x-e2e-client-ip` address
// (filled through the exhaust route) so it never limits 127.0.0.1, which the other visits use.
test.describe("visitor states of the gallery plan routes", () => {
  const LIMITED_ADDRESS = "203.0.113.61";
  let visits: { route: string; path: string; ready: string }[] = [];

  test.beforeAll(async ({ browser, request }) => {
    await loadVisitFixtures(request);
    const context = await browser.newContext({ locale: "en-US" });
    const author = await context.newPage();
    await signInFresh(author);
    const open = await seedVisitIdsFor(author, ["publicationId", "publicationRef", "templateKey"], "Chromatic 1-2-3-4");
    const quietPlanId = await seedPlan(author, [{ day: 1, count: 2, duration_minutes: 20 }], { name: "Quiet audit" });
    await publishPlan(author, quietPlanId, { title: "Quiet audit publication" });
    const quietHref = (await author.locator("#plan-published-link").getAttribute("href")) ?? "";
    await makeSignedInOnly(author, quietPlanId);
    await context.close();

    visits = [
      { route: "/gallery/plans/:key", path: `/gallery/plans/${PLAN_KEY}`, ready: "#gallery-plan-title" },
      {
        route: "/gallery/plans/:key/exercises/:template_key",
        path: `/gallery/plans/${PLAN_KEY}/exercises/${open.templateKey}`,
        ready: "#gallery-exercise-name",
      },
      // 061: the Portuguese addresses of the two team-plan pages.
      { route: "/pt-BR/gallery/plans/:key", path: `/pt-BR/gallery/plans/${PLAN_KEY}`, ready: "#gallery-plan-title" },
      {
        route: "/pt-BR/gallery/plans/:key/exercises/:template_key",
        path: `/pt-BR/gallery/plans/${PLAN_KEY}/exercises/${open.templateKey}`,
        ready: "#gallery-exercise-name",
      },
      { route: "/gallery/publications/:id", path: `/gallery/publications/${open.publicationId}`, ready: "#visitor-report" },
      {
        route: "/gallery/publications/:id/exercises/:ref",
        path: `/gallery/publications/${open.publicationId}/exercises/${open.publicationRef}`,
        ready: "#gallery-exercise-name",
      },
      { route: "/gallery/publications/:id", path: quietHref, ready: "#plan-sign-in-required" },
      {
        route: "/gallery/publications/:id",
        path: "/gallery/publications/00000000-0000-4000-8000-000000000059",
        ready: "#gallery-unavailable",
      },
    ];
  });

  test("a visitor's plan, exercise, sign-in-required and not-available pages conform in both themes at 1440 and 320", async ({
    page,
  }) => {
    for (const { route, path, ready } of visits) {
      for (const scheme of SCHEMES) {
        await emulateScheme(page, scheme);
        for (const width of WIDTHS) {
          await page.setViewportSize({ width, height: 900 });
          await page.goto(path);
          await expect(page.locator("h1").first()).toBeVisible();
          await expect(page.locator(ready)).toBeVisible();
          await expect(page.locator("#visitor-sign-in")).toBeVisible();
          await test.step(`${path} ${scheme} ${width}`, () => expectConformant(page, route));
        }
      }
    }
  });

  test("the too-many-requests page conforms in both themes at 1440 and 320", async ({ browser, request }) => {
    const response = await request.post("/__test__/public-plan-limiter/exhaust", { data: { address: LIMITED_ADDRESS } });
    expect(response.status()).toBe(204);

    const context = await browser.newContext({ locale: "en-US", extraHTTPHeaders: { "x-e2e-client-ip": LIMITED_ADDRESS } });
    const limited = await context.newPage();
    for (const scheme of SCHEMES) {
      await emulateScheme(limited, scheme);
      for (const width of WIDTHS) {
        await limited.setViewportSize({ width, height: 900 });
        const answer = await limited.goto(`/gallery/plans/${PLAN_KEY}`);
        expect(answer?.status()).toBe(429);
        await expect(limited.locator("#plan-rate-limited h1")).toBeVisible();
        await test.step(`too many requests ${scheme} ${width}`, () => expectConformant(limited, "/gallery/plans/:key"));
      }
    }
    await context.close();
  });
});

// 060 (FR-024, SC-009): the gallery list as a visitor, with results and with no results. The list
// answers a visitor in the public chrome with "Start free" as the one accent fill. The visits use
// their own address (`x-e2e-client-ip`) so the list's limit never counts the other specs' visits.
test.describe("visitor states of /gallery", () => {
  test("the visitor list, with and without results, conforms in both themes at 1440 and 320", async ({ browser }) => {
    const context = await browser.newContext({ locale: "en-US", extraHTTPHeaders: { "x-e2e-client-ip": "203.0.113.64" } });
    const page = await context.newPage();
    const visits = [
      { path: "/gallery", ready: "#gallery_plans" },
      { path: "/gallery?q=zzzz-no-such-plan", ready: "#gallery-no-results" },
    ];
    for (const { path, ready } of visits) {
      for (const scheme of SCHEMES) {
        await emulateScheme(page, scheme);
        for (const width of WIDTHS) {
          await page.setViewportSize({ width, height: 900 });
          await page.goto(path);
          await expect(page.locator("h1").first()).toBeVisible();
          await expect(page.locator(ready)).toBeVisible();
          await expect(page.locator("#visitor-sign-in")).toBeVisible();
          await expect(page.locator("#visitor-start-free")).toBeVisible();
          await test.step(`${path} ${scheme} ${width}`, () => expectConformant(page, "/gallery"));
        }
      }
    }
    await context.close();
  });
});

// 066: the Google-account page of the email link. A link is used up by the page that shows it, so
// each visit asks for a fresh link for a fresh Google-held address.
test.describe("Google-account state of /auth/email/open", () => {
  test("conforms in both themes at 1440 and 320", async ({ page, request }) => {
    await ownPlace(page);
    for (const scheme of SCHEMES) {
      await emulateScheme(page, scheme);
      for (const width of WIDTHS) {
        await page.setViewportSize({ width, height: 900 });
        await openGoogleAccountPage(page, request, "conformance-google");
        await expect(page.locator("h1").first()).toBeVisible();
        await test.step(`google account ${scheme} ${width}`, () => expectConformant(page, "/auth/email/open"));
      }
    }
  });
});

// 067: the other changed states of the email link page: the Google-account page now offers "Connect"
// (covered by the test above) and an "add this address" link opened without the asking account's session
// says to open it where it was asked for. The link is used up by the page that shows it, so each visit
// asks for a fresh one.
test.describe("wrong-account state of /auth/email/open", () => {
  test.use({ extraHTTPHeaders: placeHeaders() });

  test("conforms in both themes at 1440 and 320", async ({ page, request }) => {
    await signInWithGoogle(page, newGoogleIdentity("conformance-wrong"));
    for (const scheme of SCHEMES) {
      await emulateScheme(page, scheme);
      for (const width of WIDTHS) {
        await page.setViewportSize({ width, height: 900 });
        await openSignInMethods(page);
        const added = newAddress("conformance-wrong-added");
        await requestAddEmail(page, added);
        const link = await addLinkPathFor(request, added);
        await page.context().clearCookies();
        await page.goto(link);
        await expect(page.locator("#email-link-wrong-account")).toBeVisible();
        await test.step(`wrong account ${scheme} ${width}`, () => expectConformant(page, "/auth/email/open"));
        await signInWithGoogle(page, newGoogleIdentity("conformance-wrong"));
      }
    }
  });
});

// 045 D1: every page title is a translated sentence, never a raw message key, in both languages.
// One test per route and language (issue #103), each seeding only the ids its route reads.
for (const locale of ["pt-BR", "en-US"]) {
  test.describe(`titles in both languages: ${locale}`, () => {
    test.use({ locale });

    for (const [route, visit] of Object.entries(VISITS)) {
      test(`title of ${route} in ${locale}`, async ({ page }) => {
        await signInFresh(page);
        const ids = await seedVisitIdsFor(page, visit.needs, locale === "en-US" ? "Chromatic 1-2-3-4" : "Cromático 1-2-3-4");
        await emulateScheme(page, "dark");
        await page.setViewportSize({ width: 1440, height: 900 });
        const paths = [await visit.open(page, ids), ...(visit.also?.(ids) ?? [])];
        for (const path of paths) {
          // An id the route needs but `needs` does not name stays empty: the path then has an empty segment.
          expect(path, `${route}: path built from an empty id, add it to the entry's needs`).not.toMatch(/\/\/|.\/(\?|$)/);
          await page.goto(path);
          await expect(page.locator("h1").first()).toBeVisible();
          await visit.prepare?.(page, path, ids);
          await test.step(`${route} ${path} ${locale}`, () => expectTitle(page));
        }
      });
    }
  });
}

// SC-007: the audit fails when a radius, a gap or a well style is deliberately broken.
test.describe("audit detects drift", () => {
  test("injected styles are reported, the clean pages are not", async ({ page }) => {
    // The /practice cases need a day with blocks: WEEK has Monday to Wednesday only.
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
    await seedVisitIds(page);
    await emulateScheme(page, "dark");
    await page.setViewportSize({ width: 1440, height: 900 });

    const cases = [
      { path: "/practice", css: ".practice-tool-well { border-radius: 13px }", kind: "radiusFailures", pattern: /practice-tool-well/, ready: ".practice-tool-well" },
      { path: "/progress", css: ".progress-stats { gap: 17px }", kind: "spacingFailures", pattern: /progress-stats/, ready: ".progress-stats" },
      { path: "/practice", css: ".practice-tool-well { background: transparent }", kind: "wellFailures", pattern: /practice-tool-well/, ready: ".practice-tool-well" },
    ] as const;

    for (const { path, css, kind, pattern, ready } of cases) {
      await page.goto(path);
      await expect(page.locator("h1").first()).toBeVisible();
      // The practice wells are built by JS after the heading shows: audit only once the target is there.
      await expect(page.locator(ready).first()).toBeVisible();
      const clean = await readConformance(page);
      expect(clean.radiusFailures, `${path} radius, unmodified`).toEqual([]);
      expect(clean.spacingFailures, `${path} spacing, unmodified`).toEqual([]);
      expect(clean.wellFailures, `${path} well, unmodified`).toEqual([]);

      await page.addStyleTag({ content: css });
      const drifted = await readConformance(page);
      expect(drifted[kind].length, `${css} is reported as ${kind}`).toBeGreaterThan(0);
      expect(drifted[kind].some((f) => pattern.test(f.selector)), `${css} names its selector`).toBe(true);
    }
  });
});
