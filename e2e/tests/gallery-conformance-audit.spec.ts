import { test, expect, type Page } from "@playwright/test";
import { VISITS, expectConformant, loadVisitFixtures, registryRoutes, seedVisitIds, type Ids } from "../support/conformance";
import { signIn } from "../support/auth";
import { signInFresh } from "../support/exercises";
import { sendReport } from "../support/gallery";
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
