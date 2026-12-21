import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// Accessibility of the metronome and the tempo log of Practice (008, FR-023, SC-007), in both shipped languages.

test.use({ timezoneId: "America/Sao_Paulo" });

const VIEWPORTS = [320, 1920];
const LANGUAGES = ["pt-BR", "en"] as const;

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

/** Forces the document language the client catalog reads, before the app starts. */
async function useLanguage(page: Page, language: string) {
  await page.addInitScript((lang) => {
    const force = () => {
      if (document.documentElement.lang !== lang) document.documentElement.lang = lang;
    };
    force();
    new MutationObserver(force).observe(document.documentElement, { attributes: true, attributeFilter: ["lang"] });
  }, language);
}

async function setUp(page: Page, language = "en") {
  await page.clock.install({ time: TUESDAY_NOON });
  await useLanguage(page, language);
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 100, target_bpm: 120 }]);
  await openPractice(page);
  await expect(page.locator("#metronome")).toBeVisible();
}

for (const language of LANGUAGES) {
  for (const width of VIEWPORTS) {
    test(`axe: metronome at ${width} px in ${language}`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await setUp(page, language);
      await expectNoViolations(page);

      await page.locator("#metronome-toggle").click();
      await page.locator("#tempo-log-add").click();
      await page.clock.runFor(1100);
      await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);
      await expectNoViolations(page);
    });
  }
}

test("keyboard alone: tempo, signature, toggle, log and delete", async ({ page }) => {
  await setUp(page);

  await page.locator("#metronome-step-p5").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "105");

  await page.locator("#metronome-signature-3-4").focus();
  await page.keyboard.press("Space");
  await expect(page.locator("#metronome-signature-3-4")).toBeChecked();

  await page.locator("#metronome-toggle").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#metronome-toggle")).toHaveText("Parar metrônomo");

  await page.locator("#tempo-log-add").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);

  await page.locator("#tempo-log-list li button").first().focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(0);
  await expect(page.locator("#tempo-log-add")).toBeFocused();
});

test("controls are at least 44 px", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  await setUp(page);
  await page.locator("#tempo-log-add").click();
      await page.clock.runFor(1100);
  await expect(page.locator("#tempo-log-list > li")).toHaveCount(1);

  // The tempo log redraws once the entry is saved; measure every control in one pass so a
  // redraw cannot swap the buttons between counting and measuring.
  const boxes = await page.evaluate(() =>
    Array.from(document.querySelectorAll<HTMLElement>("#metronome button, #tempo-log button"))
      .filter((b) => b.checkVisibility())
      .map((b) => ({ id: b.id, width: b.getBoundingClientRect().width, height: b.getBoundingClientRect().height })),
  );
  expect(boxes.length).toBeGreaterThan(0);
  for (const box of boxes) {
    expect(box.height, box.id).toBeGreaterThanOrEqual(44);
    expect(box.width, box.id).toBeGreaterThanOrEqual(44);
  }
});

test("reduced motion: the metronome still runs", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await setUp(page);
  await page.locator("#metronome-toggle").click();
  await expect(page.locator("#metronome-toggle")).toHaveText("Parar metrônomo");
  await expect(page.locator("#metronome-indicator li")).toHaveCount(4);
});

// 052 Speed trainer: the mode control, the form and the end-of-run choice (FR-016, SC-003).

async function chooseTrainerWithKeys(page: Page) {
  await page.locator("#metronome-mode-fixed").focus();
  await page.keyboard.press("ArrowRight");
  await expect(page.locator("#metronome-mode-trainer")).toBeChecked();
  await expect(page.locator("#metronome-trainer")).toBeVisible();
}

test("trainer, keyboard alone: configure and start in under 30 seconds (SC-003)", async ({ page }) => {
  await setUp(page);
  const began = Date.now();

  await chooseTrainerWithKeys(page);
  // Tab leaves the checked radio for the first field; every field is reached and typed over by key.
  await page.keyboard.press("Tab");
  for (const [field, value] of [["start", "100"], ["target", "120"], ["increment", "5"], ["bars", "2"]]) {
    await expect(page.locator(`#metronome-trainer-${field}`)).toBeFocused();
    await page.keyboard.press("ControlOrMeta+A");
    await page.keyboard.type(value);
    await page.keyboard.press("Tab");
  }
  // The end-of-run choice follows the fields: arrow keys move inside the group, Space needs no mouse.
  await expect(page.locator("#metronome-trainer-hold")).toBeFocused();
  await page.keyboard.press("ArrowRight");
  await expect(page.locator("#metronome-trainer-stop")).toBeChecked();
  await page.keyboard.press("ArrowLeft");
  await expect(page.locator("#metronome-trainer-hold")).toBeChecked();

  await page.locator("#metronome-toggle").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "climbing");
  await expect(page.locator("#metronome-toggle")).toHaveText("Parar metrônomo");
  expect(Date.now() - began, "configure and start by keyboard").toBeLessThan(30_000);
});

test("trainer: arrow keys switch the mode and keep the radio group accessible", async ({ page }) => {
  await setUp(page);
  await page.locator("#metronome-mode-fixed").focus();
  await page.keyboard.press("ArrowRight");
  await expect(page.locator("#metronome-mode-trainer")).toBeChecked();
  await expect(page.locator("#metronome-mode-trainer")).toBeFocused();
  await page.keyboard.press("ArrowLeft");
  await expect(page.locator("#metronome-mode-fixed")).toBeChecked();
  await expect(page.locator("#metronome-trainer")).toBeHidden();
});

test("trainer: every control has an accessible name and a visible focus ring", async ({ page }) => {
  await setUp(page);
  await chooseTrainerWithKeys(page);

  const controls = await page.evaluate(() =>
    Array.from(document.querySelectorAll<HTMLInputElement>("#metronome-mode input, #metronome-trainer input"))
      .filter((input) => input.checkVisibility({ checkOpacity: false, checkVisibilityCSS: true }))
      .map((input) => ({
        id: input.id,
        labels: Array.from(input.labels ?? []).map((label) => label.textContent?.trim() ?? ""),
      })),
  );
  // Two mode radios, four fields, two end-of-run radios.
  expect(controls.map((control) => control.id)).toEqual([
    "metronome-mode-fixed",
    "metronome-mode-trainer",
    "metronome-trainer-start",
    "metronome-trainer-target",
    "metronome-trainer-increment",
    "metronome-trainer-bars",
    "metronome-trainer-hold",
    "metronome-trainer-stop",
  ]);
  for (const control of controls) {
    expect(control.labels.filter(Boolean), control.id).not.toHaveLength(0);
  }
  await expect(page.locator("#metronome-mode")).toHaveAccessibleName("Modo");
  await expect(page.locator("#metronome-trainer-at-target")).toHaveAccessibleName(/.+/);

  // A text field outlines itself on keyboard focus; a radio chip outlines its label.
  await page.locator("#metronome-trainer-start").focus();
  await page.keyboard.press("Shift+Tab");
  await page.keyboard.press("Tab");
  const fieldOutline = await page.locator("#metronome-trainer-start").evaluate((node) => getComputedStyle(node).outlineStyle);
  expect(fieldOutline).not.toBe("none");
  await page.locator("#metronome-mode-trainer").focus();
  await page.keyboard.press("ArrowLeft");
  await page.keyboard.press("ArrowRight");
  const chipOutline = await page
    .locator("#metronome-mode .metronome-signature-option:has(#metronome-mode-trainer)")
    .evaluate((node) => getComputedStyle(node).outlineStyle);
  expect(chipOutline).not.toBe("none");
});

for (const width of [320, 1440]) {
  test(`trainer: controls are at least 44 px and nothing overflows at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await setUp(page);
    await chooseTrainerWithKeys(page);

    // Open an error so the error rows are part of the measurement too.
    await page.locator("#metronome-trainer-target").fill("50");
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#metronome-trainer-target-error")).toBeVisible();

    const result = await page.evaluate(() => {
      const boxes = Array.from(
        document.querySelectorAll<HTMLElement>(
          "#metronome-mode .metronome-signature-option, #metronome-trainer-at-target .metronome-signature-option, #metronome-trainer-start, #metronome-trainer-target, #metronome-trainer-increment, #metronome-trainer-bars, #metronome-toggle",
        ),
      )
        .filter((node) => node.checkVisibility())
        .map((node) => ({ id: node.id || node.className, width: node.getBoundingClientRect().width, height: node.getBoundingClientRect().height }));
      const root = document.documentElement;
      // The trainer's own parts stay inside the metronome well (the well's fine-adjustment row is
      // not the trainer's and is outside this measurement).
      const well = document.querySelector<HTMLElement>("#metronome")!.getBoundingClientRect();
      const outside = Array.from(
        document.querySelectorAll<HTMLElement>("#metronome-mode, #metronome-trainer, #metronome-trainer *"),
      )
        .filter((node) => node.checkVisibility())
        .filter((node) => {
          const box = node.getBoundingClientRect();
          return box.left < well.left - 0.5 || box.right > well.right + 0.5;
        })
        .map((node) => node.id || node.className);
      return { boxes, pageOverflow: root.scrollWidth - root.clientWidth, outside };
    });
    expect(result.boxes.length).toBeGreaterThanOrEqual(9);
    for (const box of result.boxes) {
      expect(box.height, box.id).toBeGreaterThanOrEqual(44);
      expect(box.width, box.id).toBeGreaterThanOrEqual(44);
    }
    expect(result.pageOverflow, "horizontal overflow of the page").toBeLessThanOrEqual(0);
    expect(result.outside, "trainer elements outside the metronome well").toEqual([]);
  });
}

for (const width of VIEWPORTS) {
  test(`axe: trainer form, error and run at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await setUp(page);
    await chooseTrainerWithKeys(page);
    await expectNoViolations(page);

    await page.locator("#metronome-trainer-target").fill("50");
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#metronome-trainer-target-error")).toBeVisible();
    await expectNoViolations(page);

    await page.locator("#metronome-trainer-target").fill("120");
    await page.locator("#metronome-toggle").click();
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-trainer", "climbing");
    await expectNoViolations(page);
  });
}
