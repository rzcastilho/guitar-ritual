import { test, expect, type Page } from "@playwright/test";
import { VISITS, loadVisitFixtures, registryRoutes, seedVisitIds, type Ids } from "../support/conformance";
import { signInFresh } from "../support/exercises";
import { expectLayoutSound } from "../support/layout";

// 034 US4: every registry route fits strings 40% longer. The `qps-ploc` pseudo-language shows
// the Portuguese text expanded by 40% in ⟦…⟧ (contracts/catalogs-and-formats.md), signed out
// and signed in, at 320 and 1440. It runs in the gallery chain because the gallery routes need
// the starter plans, which are global.
test.describe.configure({ mode: "default" });

const WIDTHS = [1440, 320] as const;

test("every registry route is in the pseudo-language audit", () => {
  const missing = registryRoutes().filter((route) => !(route in VISITS));
  expect(missing, "registry routes the audit does not visit").toEqual([]);
});

test.beforeAll(async ({ request }) => {
  await loadVisitFixtures(request);
});

/** Turns the pseudo-language on for the browser's session (test routes only). */
async function usePseudoLanguage(page: Page) {
  await page.goto("/sign-in");
  const token = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/locale/pseudo", { form: { _csrf_token: token } });
  expect(response.status()).toBe(204);
}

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
      if (signedIn) {
        await signInFresh(page);
        ids = await seedVisitIds(page);
      }
      await usePseudoLanguage(page);
    });

    for (const [route, visit] of Object.entries(VISITS).filter(([, v]) => v.signedIn === signedIn)) {
      test(`${route} stays sound with 40% longer text at 1440 and 320`, async ({ page }) => {
        const paths = [await visit.open(page, ids), ...(visit.also?.(ids) ?? [])];
        // The email sign-in visits start from a clean browser, which drops the pseudo-language too.
        if (!signedIn) await usePseudoLanguage(page);
        for (const path of paths) {
          for (const width of WIDTHS) {
            await page.setViewportSize({ width, height: 900 });
            await page.goto(path);
            await expect(page.locator("html")).toHaveAttribute("lang", "qps-ploc");
            await expect(page.locator("h1").first()).toBeVisible();
            await test.step(`${path} ${width}`, () => expectLayoutSound(page));
          }
        }
      });
    }
  });
}
