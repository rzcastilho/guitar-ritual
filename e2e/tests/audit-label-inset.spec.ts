import { test, expect, type Page } from "@playwright/test";
import { addFromLibrary, createExercise, createPlanBoard, signInFresh } from "../support/plans";
import { expectLabelInset } from "../support/inset";
import { emulateScheme, type Scheme } from "../support/theme";

// 018 US1: every button label keeps a 12 px inset and stays on one line (ui-contract § 1).

// Pill controls only: the plan's day, block and library cards and the chord shape cards (a box
// drawing over its caption) are multi-line card buttons whose content is laid out by the card,
// not a single label.
const SCOPE = [
  "button:not([id$='-select']):not([id^='library-exercise-']):not([id^='practice-block-']):not([id^='chord-shape-'])",
  "a.primary-button",
  "a.secondary-button",
  "a.outline-button",
  "a.action-link",
].join(", ");

const VIEWPORTS = [
  { name: "desktop", width: 1440, height: 900 },
  { name: "mobile", width: 390, height: 844 },
];
const SCHEMES: Scheme[] = ["dark", "light"];

for (const viewport of VIEWPORTS) {
  for (const scheme of SCHEMES) {
    test.describe(`${viewport.name} ${scheme}`, () => {
      test.use({ viewport: { width: viewport.width, height: viewport.height } });

      test.beforeEach(async ({ page }) => {
        await emulateScheme(page, scheme);
      });

      test("landing and sign-in", async ({ page }) => {
        await page.goto("/");
        await expect(page.locator("#landing-hero-title")).toBeVisible();
        await expectLabelInset(page, { scope: SCOPE });

        await page.goto("/sign-in");
        await expect(page.locator("#google-sign-in")).toBeVisible();
        await expectLabelInset(page, { scope: SCOPE });
      });

      test("plan with a block selected, practice and exercises", async ({ page }) => {
        // Wednesday, the day the block is added to, so Practice opens that day's session.
        await page.clock.install({ time: new Date("2026-12-09T15:00:00Z") });
        await signInFresh(page);
        await createExercise(page, { name: "Escalas maiores", duration: "15" });
        await createPlanBoard(page);
        await page.locator("#day-3-select").click();
        await addFromLibrary(page, "Escalas maiores");
        await expect(page.locator("#block-rule")).toBeVisible();
        await expectLabelInset(page, { scope: SCOPE });

        await page.goto("/practice");
        await expect(page.locator("main")).toBeVisible();
        await expectLabelInset(page, { scope: SCOPE });

        await page.goto("/exercises");
        await expect(page.locator("#delete-exercise, [id^='delete-']").first()).toBeVisible();
        await expectLabelInset(page, { scope: SCOPE });
      });

      test("exercise editor and the open account menu", async ({ page }) => {
        await signInFresh(page);
        await createExercise(page, { name: "Escalas maiores", duration: "15" });
        await page.goto("/exercises");
        await page.locator("[id^='edit-']").first().click();
        await expect(page.locator("#delete-exercise")).toBeVisible();
        await expectLabelInset(page, { scope: SCOPE });

        await openAccountMenu(page);
        await expectLabelInset(page, { scope: SCOPE });
      });
    });
  }
}

async function openAccountMenu(page: Page) {
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-panel")).toBeVisible();
}
