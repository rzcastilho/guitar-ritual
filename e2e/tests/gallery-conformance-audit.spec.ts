import { test, expect, type Page } from "@playwright/test";
import { expectConformant, registryRoutes } from "../support/conformance";
import { createExercise, signInFresh } from "../support/exercises";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";
import { audioItem, clip, diagram, loadTemplates, openTemplateView, tablature, template } from "../support/templates";
import { seedPlan } from "../support/plans";
import { emulateScheme, type Scheme } from "../support/theme";

// Constitution Principle VIII, rule 2 (issue #59 § N): every route of the `06-screens.md` registry
// passes the runtime conformance audit in both themes at 1440 and 320. It runs in the gallery chain
// because the gallery routes need the starter plans, which are global.
test.describe.configure({ mode: "default" });

const PLAN_KEY = "pentatonic-starter";
const WEEK = [1, 2, 3].map((day) => ({ day, count: 2, duration_minutes: 15, start_bpm: 60, target_bpm: 80 }));

type Visit = { signedIn: boolean; open: (page: Page, ids: Ids) => Promise<string>; also?: (ids: Ids) => string[] };
type Ids = { planId: string; exerciseId: string; templateKey: string; templateId: string };

// How the audit reaches each registry route. A registry route with no entry fails the suite.
const VISITS: Record<string, Visit> = {
  "/": { signedIn: false, open: async () => "/" },
  "/sign-in": { signedIn: false, open: async () => "/sign-in" },
  "/terms": { signedIn: false, open: async () => "/terms" },
  "/privacy": { signedIn: false, open: async () => "/privacy" },
  "/offline": { signedIn: false, open: async () => "/offline" },
  "404": { signedIn: false, open: async () => "/this-path-does-not-exist" },
  "500": { signedIn: false, open: async () => "/__test__/boom" },
  "/plan": { signedIn: true, open: async () => "/plan" },
  "/plan/:id": { signedIn: true, open: async (_page, ids) => `/plan/${ids.planId}` },
  "/plans": { signedIn: true, open: async () => "/plans" },
  "/practice": { signedIn: true, open: async () => "/practice" },
  "/exercises": { signedIn: true, open: async () => "/exercises" },
  "/exercises/new": { signedIn: true, open: async () => "/exercises/new" },
  // The own exercise and, as a second audited visit, the library view of a template with material.
  "/exercises/:id": {
    signedIn: true,
    open: async (_page, ids) => `/exercises/${ids.exerciseId}`,
    also: (ids) => [`/exercises/${ids.templateId}`],
  },
  "/progress": { signedIn: true, open: async () => "/progress" },
  "/gallery": { signedIn: true, open: async () => "/gallery" },
  "/gallery/plans/:key": { signedIn: true, open: async () => `/gallery/plans/${PLAN_KEY}` },
  "/gallery/plans/:key/exercises/:template_key": {
    signedIn: true,
    open: async (_page, ids) => `/gallery/plans/${PLAN_KEY}/exercises/${ids.templateKey}`,
  },
};

test("every registry route is in the audit", () => {
  const missing = registryRoutes().filter((route) => !(route in VISITS));
  expect(missing, "registry routes the audit does not visit").toEqual([]);
});

test.beforeAll(async ({ request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
  // A starter template the plan uses carries a clip, an audio item, a tablature and a diagram, so
  // both changed routes (the gallery exercise and the library template view) are audited with material.
  await loadTemplates(request, [
    template("chromatic-1-2-3-4", "Cromático 1-2-3-4", {
      category: "warm_up",
      default_duration_minutes: 5,
      texts: {
        pt: { name: "Cromático 1-2-3-4", instructions: "Toque a sequência cromática 1-2-3-4 em cada corda." },
        en: { name: "Chromatic 1-2-3-4", instructions: "Play the 1-2-3-4 chromatic sequence on each string." },
      },
      clips: [clip()],
      audio_items: [audioItem()],
      tablature: tablature(),
      fretboard: diagram(),
    }),
  ]);
});

const SCHEMES: Scheme[] = ["dark", "light"];
const WIDTHS = [1440, 320] as const;

for (const signedIn of [false, true]) {
  test.describe(signedIn ? "signed in" : "signed out", () => {
    let ids: Ids = { planId: "", exerciseId: "", templateKey: "", templateId: "" };

    test.beforeEach(async ({ page }) => {
      if (!signedIn) return;
      await signInFresh(page);
      const planId = await seedPlan(page, WEEK);
      await createExercise(page, { name: "Audit exercise" });
      const exerciseId = page.url().split("/exercises/")[1].split("?")[0];
      await page.goto(`/gallery/plans/${PLAN_KEY}`);
      const link = page.locator("#gallery-exercises a[id$='-open']").first();
      const templateKey = ((await link.getAttribute("id")) ?? "").replace(/^gallery-exercise-|-open$/g, "");
      await page.goto("/exercises");
      await openTemplateView(page, "Cromático 1-2-3-4");
      const templateId = page.url().split("/exercises/")[1].split("?")[0];
      ids = { planId, exerciseId, templateKey, templateId };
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
              await test.step(`${path} ${scheme} ${width}`, () => expectConformant(page, route));
            }
          }
        }
      });
    }
  });
}
