import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signInFresh } from "../support/exercises";
import { addFromLibrary, createPlanBoard } from "../support/plans";
import { TUESDAY_NOON, openPractice } from "../support/practice";
import { customizeTemplate, loadTemplates, openLibrary, openTemplateView, tablature, template, templateWithMaterial, variation } from "../support/templates";

// US4: the material of a template is shown read-only where the template is shown, carried into
// Customize, and practiced from a block that points at the template.

test.use({ timezoneId: "America/Sao_Paulo" });

const uniqueId = () => `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

test("the library view shows the material read-only and a template without material shows none", async ({ page, request }) => {
  const id = uniqueId();
  await loadTemplates(request, [
    templateWithMaterial(`mat-${id}`, `Com material ${id}`),
    template(`bare-${id}`, `Sem material ${id}`),
  ]);

  await signInFresh(page);
  await openLibrary(page);
  await openTemplateView(page, `Com material ${id}`);

  await expect(page.locator("#template-material")).toBeVisible();
  await expect(page.locator("#template-clip-list .clip-row")).toHaveCount(2);
  await expect(page.locator("#template-audio-list .audio-row")).toHaveCount(2);
  await expect(page.locator("#template-tablature figure")).toBeVisible();
  await expect(page.locator("#template-fretboard .fb-session")).toBeVisible();
  await expect(page.locator("#template-material input")).toHaveCount(0);
  await expect(page.locator("#template-material button.chip, #template-material .clip-remove, #template-material .audio-remove")).toHaveCount(0);

  // The thumbnail opens the preview player.
  await page.locator("#template-clip-list .clip-thumb").first().click();
  await expect(page.locator("#clip-preview")).toBeVisible();

  await openLibrary(page);
  await openTemplateView(page, `Sem material ${id}`);
  await expect(page.locator("#template-material")).toHaveCount(0);
});

test("a template with labeled tablatures shows the read-only switcher, the legacy shape shows none", async ({ page, request }) => {
  const id = uniqueId();
  await loadTemplates(request, [
    templateWithMaterial(`many-${id}`, `Variações ${id}`, {
      tablature: undefined,
      tablatures: [
        variation("Position 5", { tempo_hint: 90 }),
        variation("Legato", { notes: [[2, 1, 3, "h"]] }),
        variation("Alternate", { signature: "3/4", notes: [] }),
      ],
    }),
    templateWithMaterial(`legacy-${id}`, `Legado ${id}`, { tablature: tablature() }),
  ]);

  await signInFresh(page);
  await openLibrary(page);
  await openTemplateView(page, `Variações ${id}`);

  const tablist = page.locator("#template-tablature-switcher");
  await expect(tablist).toHaveAttribute("role", "tablist");
  await expect(tablist.getByRole("tab")).toHaveText(["Position 5", "Legato", "Alternate"]);
  await expect(page.locator("#template-tablature-tab-0")).toHaveAttribute("aria-selected", "true");
  await expect(page.locator("#template-tablature figure")).toHaveCount(1);
  await expect(page.locator("#template-tablature .tab-row[data-string='6'] .tab-cell[data-position='1']")).toHaveText("5");

  await page.locator("#template-tablature-tab-1").click();
  await expect(page.locator("#template-tablature-tab-1")).toHaveAttribute("aria-selected", "true");
  await expect(page.locator("#template-tablature-announce")).toHaveText("Legato, 2 de 3");
  await expect(page.locator("#template-tablature .tab-row[data-string='2'] .tab-cell[data-position='1']")).toHaveText("3h");

  // The view keeps no selection between visits: it opens on the first tablature again.
  await openLibrary(page);
  await openTemplateView(page, `Variações ${id}`);
  await expect(page.locator("#template-tablature-tab-0")).toHaveAttribute("aria-selected", "true");

  // The legacy single-tablature shape of the same push is one unlabeled tablature: no switcher.
  await openLibrary(page);
  await openTemplateView(page, `Legado ${id}`);
  await expect(page.locator("#template-tablature figure")).toBeVisible();
  await expect(page.locator("#template-tablature-switcher")).toHaveCount(0);
  await expect(page.locator("#template-tablature-announce")).toHaveCount(0);
});

test("Customize holds the material and Save stores it on the own exercise", async ({ page, request }) => {
  const id = uniqueId();
  await loadTemplates(request, [templateWithMaterial(`cust-${id}`, `Personalizar ${id}`)]);

  await signInFresh(page);
  await openLibrary(page);
  await customizeTemplate(page, `Personalizar ${id}`);

  await expect(page.locator("#clip-list .clip-row")).toHaveCount(2);
  await expect(page.locator("#audio-list .audio-row")).toHaveCount(2);

  await page.locator("#save-exercise-bottom").click();
  await expect(page).toHaveURL(/\/exercises\/[0-9a-f-]{36}/);
  await expect(page.locator("#clip-list .clip-row")).toHaveCount(2);
  await expect(page.locator("#audio-list .audio-row")).toHaveCount(2);
});

test("a block that points at a template practices its material, offline included", async ({ page, request, context }) => {
  const id = uniqueId();
  const name = `Prática ${id}`;
  await loadTemplates(request, [templateWithMaterial(`prac-${id}`, name)]);

  await page.clock.install({ time: TUESDAY_NOON });
  await signInFresh(page);
  await createPlanBoard(page);
  await page.locator("#day-2-select").click();
  await addFromLibrary(page, name);

  await openPractice(page);
  await expect(page.locator("#practice-engine")).toContainText(name);
  await expect(page.locator("#practice-material")).toBeVisible();
  await expect(page.locator("#practice-audio-list li")).toHaveCount(2);
  await expect(page.locator("#practice-tablature")).toBeVisible();

  await context.setOffline(true);
  await expect(page.locator("#practice-engine")).toContainText(name);
  await expect(page.locator("#practice-tablature")).toBeVisible();
});

for (const width of [320, 768, 1440]) {
  test(`the material card has no violations and no horizontal overflow at ${width}`, async ({ page, request }) => {
    const id = uniqueId();
    await loadTemplates(request, [templateWithMaterial(`a11y-${id}`, `Acessível ${id}`)]);

    await signInFresh(page);
    await page.setViewportSize({ width, height: 900 });
    await openLibrary(page);
    await openTemplateView(page, `Acessível ${id}`);
    await expect(page.locator("#template-fretboard .fb-session")).toBeVisible();

    await expectNoViolations(page);
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth > document.documentElement.clientWidth);
    expect(overflow).toBe(false);
  });
}
