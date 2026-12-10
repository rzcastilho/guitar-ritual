import { test, expect } from "@playwright/test";
import { signInFresh } from "../support/exercises";
import {
  marked,
  openNewWithFretboard,
  pickMode,
  pickRegion,
  regionHint,
  regionStatus,
  setFret,
  storedFretboard,
} from "../support/fretboard";

// US1: crop the diagram to a fret range (quickstart § 3).

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  await openNewWithFretboard(page);
  await pickMode(page, "scale");
});

test("fret range 5–8 marks only notes on those frets and states them", async ({ page }) => {
  await pickRegion(page, "frets");
  await setFret(page, "from", "5");
  await setFret(page, "to", "8");

  await expect(regionHint(page)).toHaveText(/(Frets|Casas) 5–8/);
  await expect(regionStatus(page)).toContainText(/(Frets|Casas) 5–8/);
  const frets = await marked(page).evaluateAll((cells) => cells.map((c) => Number((c as HTMLElement).dataset.fret)));
  expect(frets.length).toBeGreaterThan(0);
  expect(frets.every((f) => f >= 5 && f <= 8)).toBe(true);
  await expect(page.locator("#fb-pos-1-2")).toHaveAttribute("data-outside", "true");
  expect(await storedFretboard(page)).toMatchObject({ region: { kind: "frets", from: 5, to: 8 } });
});

test("the bounds push each other and typed values are clamped", async ({ page }) => {
  await pickRegion(page, "frets");
  await setFret(page, "from", "10");
  await setFret(page, "to", "7");
  await expect(page.locator("#fretboard-fret-from-input")).toHaveValue("7");
  await expect(page.locator("#fretboard-fret-to-input")).toHaveValue("7");

  await setFret(page, "to", "25");
  await expect(page.locator("#fretboard-fret-to-input")).toHaveValue("17");
  await setFret(page, "from", "-1");
  await expect(page.locator("#fretboard-fret-from-input")).toHaveValue("0");
});

test("an empty range says no notes are marked", async ({ page }) => {
  await pickRegion(page, "frets");
  for (let string = 1; string <= 6; string++) await page.locator(`#fretboard-string-${string}`).click();
  await setFret(page, "from", "5");
  await setFret(page, "to", "8");
  await expect(regionStatus(page)).toHaveText(/(In the session it shows as: no notes marked · Frets|Na sessão aparece como: nenhuma nota marcada · Casas) 5–8/);
});

test("whole neck restores every note and the hint", async ({ page }) => {
  await pickRegion(page, "frets");
  await setFret(page, "from", "5");
  await setFret(page, "to", "5");
  await pickRegion(page, "whole");
  await expect(regionHint(page)).toHaveText(/Shows the notes on every fret, 0 to 17\.|Mostra as notas em todas as casas, de 0 a 17\./);
  await expect(page.locator("#fretboard-board [data-outside]")).toHaveCount(0);
});

// US2: show a CAGED region (quickstart § 3).

test("CAGED shape E on G major shows frets 3–7 and follows the root", async ({ page }) => {
  await page.locator("#fretboard-root-7").click();
  await pickRegion(page, "caged");
  await page.locator("#fretboard-shape-E").click();
  await expect(page.locator("#fretboard-shape-E")).toHaveAttribute("aria-pressed", "true");

  await expect(regionHint(page)).toHaveText(/(Frets|Casas) 3–7/);
  await expect(regionStatus(page)).toContainText(/(Frets|Casas) 3–7/);
  const frets = await marked(page).evaluateAll((cells) => cells.map((c) => Number((c as HTMLElement).dataset.fret)));
  expect(frets.length).toBeGreaterThan(0);
  expect(frets.every((f) => f >= 3 && f <= 7)).toBe(true);
  expect(await storedFretboard(page)).toMatchObject({ region: { kind: "caged", shape: "E" } });

  await page.locator("#fretboard-root-9").click();
  await expect(regionHint(page)).toHaveText(/(Frets|Casas) 5–9/);
});

test("a tuning change moves the CAGED window", async ({ page }) => {
  await page.locator("#fretboard-root-7").click();
  await pickRegion(page, "caged");
  await page.locator("#fretboard-shape-E").click();
  await page.locator("#tablature-tuning-drop_d").click();
  await page.locator("#tablature-tuning-continue").click();
  await expect(regionHint(page)).toHaveText(/(Frets|Casas) 3–7/);

  await page.locator("#tablature-tuning-half_step_down").click();
  await page.locator("#tablature-tuning-continue").click();
  await expect(regionHint(page)).toHaveText(/(Frets|Casas) 4–8/);
});

test("CAGED works in chord mode", async ({ page }) => {
  await pickMode(page, "chord");
  await page.locator("#fretboard-root-7").click();
  await pickRegion(page, "caged");
  await page.locator("#fretboard-shape-E").click();
  await expect(regionHint(page)).toHaveText(/(Frets|Casas) 3–7/);
  await expect(page.locator("#fretboard-shape")).toBeVisible();
});

// US3: notes per string (quickstart § 4).

test("A minor position 1 marks three notes per string", async ({ page }) => {
  await page.locator("#fretboard-root-9").click();
  await page.locator("#fretboard-scale").selectOption("minor");
  await pickRegion(page, "nps");
  await expect(page.locator("#fretboard-position-value")).toHaveText(/(Position|Posição) 1/);
  await expect(page.locator("#fb-pos-6-5")).toHaveAttribute("data-kind", /.+/);
  await expect(page.locator("#fb-pos-6-7")).toHaveAttribute("data-kind", /.+/);
  await expect(page.locator("#fb-pos-6-8")).toHaveAttribute("data-kind", /.+/);
  expect(await marked(page).count()).toBe(18);
  expect(await storedFretboard(page)).toMatchObject({ region: { kind: "nps", position: 1 } });
});

test("pentatonic has five positions and two notes per string", async ({ page }) => {
  await page.locator("#fretboard-scale").selectOption("minor_pentatonic");
  await pickRegion(page, "nps");
  await expect(page.locator("#fretboard-position-value")).toHaveText(/1.*5/);
  expect(await marked(page).count()).toBe(12);
  for (let i = 0; i < 4; i++) await page.locator("#fretboard-position-inc").click();
  await expect(page.locator("#fretboard-position-inc")).toBeDisabled();
});

test("blues and chord fall back to Whole neck with a notice", async ({ page }) => {
  await pickRegion(page, "nps");
  await page.locator("#fretboard-scale").selectOption("blues");
  await expect(page.locator("#fretboard-region-notice")).toBeVisible();
  await expect(page.locator("#fretboard-region-whole")).toHaveAttribute("aria-pressed", "true");
  await pickRegion(page, "frets");
  await expect(page.locator("#fretboard-region-notice")).toBeHidden();

  await pickMode(page, "chord");
  await expect(page.locator("#fretboard-region-nps")).toHaveAttribute("aria-disabled", "true");
});

test("F melodic minor position 7 spans frets 11–17", async ({ page }) => {
  await page.locator("#fretboard-root-5").click();
  await page.locator("#fretboard-scale").selectOption("melodic_minor");
  await pickRegion(page, "nps");
  for (let i = 0; i < 6; i++) await page.locator("#fretboard-position-inc").click();
  await expect(regionHint(page)).toHaveText(/(Frets|Casas) 11–17/);
});

// SC-003: a region change repaints the diagram within 0.2 s, without the server.

test("a region click repaints the diagram in under 200 ms", async ({ page }) => {
  await page.locator("#fretboard-root-7").click();
  await pickRegion(page, "caged");
  await page.locator("#fretboard-shape-A").click();
  await expect(page.locator("#fretboard-shape-A")).toHaveAttribute("aria-pressed", "true");

  const elapsed = await page.evaluate(
    () =>
      new Promise<number>((resolve) => {
        const hint = document.querySelector("#fretboard-region-hint") as HTMLElement;
        const before = hint.textContent;
        const start = performance.now();
        const poll = () => {
          if (hint.textContent !== before) resolve(performance.now() - start);
          else requestAnimationFrame(poll);
        };
        (document.querySelector("#fretboard-shape-E") as HTMLElement).click();
        poll();
      }),
  );
  expect(elapsed).toBeLessThan(200);
});

// SC-002 scripted flow: crop a scale to a CAGED shape in a handful of clicks.

test("cropping a scale to a CAGED shape takes four clicks", async ({ page }) => {
  await page.locator("#fretboard-root-7").click();
  await pickRegion(page, "caged");
  await page.locator("#fretboard-shape-E").click();
  await expect(regionHint(page)).toHaveText(/(Frets|Casas) 3–7/);
  expect(await storedFretboard(page)).toMatchObject({ region: { kind: "caged", shape: "E" } });
});
