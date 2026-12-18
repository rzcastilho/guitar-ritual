import { test, expect, type Page } from "@playwright/test";
import { installFakeMicrophone, setMicFrequency } from "../support/microphone";
import { PRACTICE_WIDTHS, expectNoPageHScroll } from "../support/layout";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import { expectTargetsLargeEnough } from "../support/targets";

// Layout of the Note Reader well (101, FR-022, SC-009): no horizontal overflow from 320 to 1920 points
// in every phase and both languages, the trail wraps, and the well keeps one height across phases.

test.use({ timezoneId: "America/Sao_Paulo" });

async function setUp(page: Page, width: number, { explained = true, reject }: { explained?: boolean; reject?: string } = {}) {
  await page.setViewportSize({ width, height: 900 });
  if (explained) await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
  await installFakeMicrophone(page, { frequency: 82.41, reject });
  await page.clock.install({ time: TUESDAY_NOON });
  await page.clock.resume();
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["note_reader"] }]);
  await openPractice(page);
  await expect(page.locator("#note-reader")).toBeVisible();
}

const height = async (page: Page) => Math.round((await page.locator("#note-reader").boundingBox())!.height);
const phase = (page: Page, value: string) => expect(page.locator("#note-reader")).toHaveAttribute("data-phase", value);
const midiHz = (midi: number) => 440 * Math.pow(2, (midi - 69) / 12);

for (const locale of ["pt-BR", "en-US"]) {
  test.describe(locale, () => {
    test.use({ locale });

    for (const width of PRACTICE_WIDTHS) {
      test(`at ${width}: no overflow in explain, start and listening, same well height`, async ({ page }) => {
        await setUp(page, width, { explained: false });
        await phase(page, "explain");
        await expectNoPageHScroll(page);
        await expectTargetsLargeEnough(page);
        const atExplain = await height(page);

        await page.locator("#note-reader-allow").click();
        await phase(page, "listening");
        await expect(page.locator("#note-reader-note")).toHaveText("E2");
        await expectNoPageHScroll(page);
        await expectTargetsLargeEnough(page);
        const atListening = await height(page);

        await page.locator("#note-reader-stop").click();
        await phase(page, "start");
        await expectNoPageHScroll(page);
        const atStart = await height(page);

        expect(Math.abs(atListening - atStart)).toBeLessThanOrEqual(2);
        expect(Math.abs(atExplain - atStart)).toBeLessThanOrEqual(2);
      });

      test(`at ${width}: no overflow in error and the height matches the start phase`, async ({ page }) => {
        await setUp(page, width, { reject: "NotAllowedError" });
        await phase(page, "start");
        const atStart = await height(page);
        await page.locator("#note-reader-start").click();
        await phase(page, "error");
        await expectNoPageHScroll(page);
        await expectTargetsLargeEnough(page);
        expect(Math.abs((await height(page)) - atStart)).toBeLessThanOrEqual(2);
      });
    }
  });
}

test("at 320 the full trail wraps onto more than one row without overflow", async ({ page }) => {
  await setUp(page, 320);
  await page.locator("#note-reader-start").click();
  await phase(page, "listening");
  await expect(page.locator("#note-reader-trail li")).toHaveText(["E2"], { timeout: 4000 });
  // Eight distinct stable notes, each held past the stability window.
  for (let midi = 44; midi < 51; midi++) {
    await setMicFrequency(page, midiHz(midi));
    await page.waitForTimeout(500);
  }
  await expect(page.locator("#note-reader-trail li")).toHaveCount(8, { timeout: 4000 });
  await expectNoPageHScroll(page);
  const tops = await page.locator("#note-reader-trail li").evaluateAll((els) => new Set(els.map((e) => Math.round(e.getBoundingClientRect().top))).size);
  expect(tops).toBeGreaterThan(1);
  const wellWidth = (await page.locator("#note-reader").boundingBox())!.width;
  const right = await page.locator("#note-reader-trail li").evaluateAll((els) => Math.max(...els.map((e) => e.getBoundingClientRect().right)));
  const wellRight = (await page.locator("#note-reader").boundingBox())!.x + wellWidth;
  expect(right).toBeLessThanOrEqual(wellRight + 1);
});
