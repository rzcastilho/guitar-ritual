import { test, expect, type Page } from "@playwright/test";
import { VISITS, expectConformant, loadVisitFixtures, registryRoutes, seedVisitIds, type Ids } from "../support/conformance";
import { signInFresh } from "../support/exercises";
import { emulateScheme, type Scheme } from "../support/theme";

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
