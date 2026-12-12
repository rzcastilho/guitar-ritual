import { test, expect } from "@playwright/test";
import { createExercise, signInFresh } from "../support/exercises";
import { openNewWithFretboard, pickMode } from "../support/fretboard";
import { mintTeamToken, openLibrary, pushTemplates, template } from "../support/templates";
import { plan, pushPlans } from "../support/gallery";

// 034 US3: team content follows the interface language with whole-item Portuguese fallback,
// gallery search and copy use the shown language, own text never changes, and music terms are
// translated while note names stay the same.

test.use({ locale: "en-US" });

const unique = () => `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;

test("templates, gallery search and copy follow the English interface", async ({ page, request }) => {
  const id = unique();
  const token = await mintTeamToken(request, "i18n-content");

  const both = template(`i18n-both-${id}`, `Escala ${id}`);
  both.texts = {
    pt: { name: `Escala ${id}`, instructions: "Instrução em português" },
    en: { name: `Scale ${id}`, instructions: "English instructions" },
  };
  const onlyPt = template(`i18n-pt-${id}`, `Somente ${id}`);
  onlyPt.texts = { pt: { name: `Somente ${id}`, instructions: "Só em português" } };

  await pushTemplates(request, token, [both, onlyPt]);
  await pushPlans(
    request,
    token,
    [
      plan(`i18n-plan-${id}`, "unused", {
        texts: {
          pt: { title: `Semana ${id}`, description: "Descrição" },
          en: { title: `Weekly ${id}`, description: "Description" },
        },
        blocks: [
          { template: both.key, day: 1, position: 1, duration_minutes: 10, start_bpm: 60, target_bpm: 80 },
          { template: onlyPt.key, day: 1, position: 2, duration_minutes: 10, start_bpm: 60, target_bpm: 80 },
        ],
      }),
    ],
  );

  await signInFresh(page);
  await expect(page.locator("html")).toHaveAttribute("lang", "en-US");

  // The own exercise keeps its Portuguese text; the template with an English text is shown in
  // English; the one with no English text falls back, as a whole item, to Portuguese.
  await createExercise(page, { name: `Minha escala ${id}`, instructions: "Devagar." });
  await openLibrary(page);
  await page.locator("#exercise-search").fill(id);
  await expect(page.locator("#exercises li[data-origin=template]", { hasText: `Scale ${id}` })).toHaveCount(1);
  await expect(page.locator("#exercises li[data-origin=template]", { hasText: `Somente ${id}` })).toHaveCount(1);
  await expect(page.locator("#exercises li[data-origin=template]", { hasText: `Escala ${id}` })).toHaveCount(0);
  await expect(page.locator("#exercises li", { hasText: `Minha escala ${id}` })).toHaveCount(1);

  // Search matches the shown name only.
  await page.locator("#exercise-search").fill(`Escala ${id}`);
  await expect(page.locator("#exercises li[data-origin=template]")).toHaveCount(0);

  // The gallery is searched by the English title, and not by the Portuguese one.
  await page.goto("/gallery");
  await page.locator("#gallery-q").fill(`weekly ${id}`);
  await expect(page.locator(`#gallery-plan-link-i18n-plan-${id}`)).toBeVisible();
  await page.locator("#gallery-q").fill(`semana ${id}`);
  await expect(page.locator(`#gallery-plan-link-i18n-plan-${id}`)).toHaveCount(0);

  // The copy is made in English, with the Portuguese fallback for the untranslated template.
  await page.goto(`/gallery/plans/i18n-plan-${id}`);
  await expect(page.locator("#gallery-plan-title")).toHaveText(`Weekly ${id}`);
  await page.locator("#gallery-copy").click();
  await page.locator("#gallery-copy-yes").click();
  await expect(page).toHaveURL(/\/practice$/);

  await openLibrary(page);
  await page.locator("#exercise-search").fill(id);
  const mine = page.locator("#exercises-mine li");
  await expect(mine.filter({ hasText: `Scale ${id}` })).toHaveCount(1);
  await expect(mine.filter({ hasText: `Somente ${id}` })).toHaveCount(1);
  await expect(mine.filter({ hasText: `Minha escala ${id}` })).toHaveCount(1);
});

test("scale and chord names are translated and note names are identical", async ({ page }) => {
  await signInFresh(page);
  await openNewWithFretboard(page);
  await pickMode(page, "both");

  await expect(page.locator("#fretboard-scale option[value=major]")).toHaveText("Major (Ionian)");
  await expect(page.locator("#fretboard-chord option[value=min7]")).toHaveText("Minor 7th");
  const notesInEnglish = await page.locator("#fretboard-root button").allTextContents();
  expect(notesInEnglish).toHaveLength(12);

  // Switching the account to Portuguese re-renders the open editor: the names change, the notes do not.
  await page.locator("#account-menu-trigger").click();
  await page.locator("#language-option-pt-BR").click();
  await expect(page.locator("html")).toHaveAttribute("lang", "pt-BR");
  await expect(page.locator("#fretboard-scale option[value=major]")).toHaveText("Maior (Jônio)");
  expect(await page.locator("#fretboard-root button").allTextContents()).toEqual(notesInEnglish);
});
