import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { installFakeMicrophone, setMicFrequency, silenceMic } from "../support/microphone";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import { expectTargetsLargeEnough } from "../support/targets";

// Accessibility of the Note Reader well (101): axe clean in every phase, one polite live region that
// speaks once per stable note, a labeled trail, keyboard reach and 44-point targets, the cents
// direction in text, and no animation under reduced motion.

test.use({ timezoneId: "America/Sao_Paulo", locale: "en-US" });

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
}

async function setUp(
  page: Page,
  { explained = true, reject, tools = ["note_reader"] }: { explained?: boolean; reject?: string; tools?: string[] } = {},
) {
  if (explained) await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
  await installFakeMicrophone(page, { frequency: 82.41, reject });
  await page.clock.install({ time: TUESDAY_NOON });
  await page.clock.resume();
  await signInFresh(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools }]);
  await openPractice(page);
  await expect(page.locator("#note-reader")).toBeVisible();
}

const phase = (page: Page, value: string) => expect(page.locator("#note-reader")).toHaveAttribute("data-phase", value);

for (const width of [320, 1440]) {
  test(`axe: explain, start, listening and error at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await setUp(page, { explained: false });
    await phase(page, "explain");
    await expectNoViolations(page);
    await page.locator("#note-reader-allow").click();
    await phase(page, "listening");
    await expect(page.locator("#note-reader-trail li")).toHaveText(["E2"], { timeout: 4000 });
    await expectNoViolations(page);
    await page.locator("#note-reader-stop").click();
    await phase(page, "start");
    await expectNoViolations(page);
  });

  test(`axe: error at ${width} px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await setUp(page, { reject: "NotAllowedError" });
    await page.locator("#note-reader-start").click();
    await phase(page, "error");
    await expectNoViolations(page);
  });
}

test("one polite status region speaks once per stable note and never for frequency, cents or clearing", async ({ page }) => {
  await setUp(page);
  const announce = page.locator("#note-reader-announce");
  await expect(announce).toHaveAttribute("role", "status");
  await expect(announce).toHaveAttribute("aria-live", "polite");
  await expect(page.locator("#note-reader [aria-live]")).toHaveCount(1);

  // Sample the region's text from now on and keep each change; the well re-renders its nodes on a
  // phase change, so the sampler looks the element up again each time.
  await page.evaluate(() => {
    const w = window as unknown as { __announced: string[] };
    w.__announced = [];
    let last = "";
    setInterval(() => {
      const text = document.getElementById("note-reader-announce")?.textContent ?? "";
      if (text !== last) w.__announced.push(text);
      last = text;
    }, 10);
  });
  const announced = () => page.evaluate(() => (window as unknown as { __announced: string[] }).__announced);

  await page.locator("#note-reader-start").click();
  await phase(page, "listening");
  await expect(page.locator("#note-reader [aria-live]")).toHaveCount(1);
  await expect(announce).toHaveText("E2", { timeout: 4000 });
  // A small drift changes the cents on screen, not the note: nothing is announced.
  await setMicFrequency(page, 82.41 * Math.pow(2, 15 / 1200));
  await expect(page.locator("#note-reader-detail")).toContainText("+");
  await page.waitForTimeout(600);
  await silenceMic(page);
  await expect(page.locator("#note-reader")).toHaveAttribute("data-has-reading", "false", { timeout: 4000 });
  await page.waitForTimeout(600);
  expect(await announced()).toEqual(["E2"]);

  await setMicFrequency(page, 110);
  await expect(announce).toHaveText("A2", { timeout: 4000 });
  expect(await announced()).toEqual(["E2", "A2"]);
});

test("the trail is a labeled ordered list and the cents direction reads from the text sign", async ({ page }) => {
  await setUp(page);
  await page.locator("#note-reader-start").click();
  await phase(page, "listening");
  const trail = page.locator("ol#note-reader-trail");
  await expect(trail).toHaveAttribute("aria-label", "Notes just played");
  await expect(trail.locator("li")).toHaveText(["E2"], { timeout: 4000 });
  await setMicFrequency(page, 220 * Math.pow(2, 20 / 1200));
  await expect(page.locator("#note-reader-detail")).toContainText("+20 cents");
  await setMicFrequency(page, 220 * Math.pow(2, -20 / 1200));
  await expect(page.locator("#note-reader-detail")).toContainText("−20 cents");
});

test("keyboard: every control is reachable, focus is visible, names are accessible and targets are 44 points", async ({ page }) => {
  await setUp(page, { explained: false });
  const allow = page.locator("#note-reader-allow");
  await allow.focus();
  await expect(allow).toBeFocused();
  await expect(allow).toHaveAccessibleName("Allow microphone");
  await expectTargetsLargeEnough(page);
  await page.keyboard.press("Enter");
  await phase(page, "listening");

  const stop = page.locator("#note-reader-stop");
  await expect(stop).toBeFocused();
  await expect(stop).toHaveAccessibleName("Stop Note Reader");
  const outline = await stop.evaluate((e) => {
    const s = getComputedStyle(e);
    return { style: s.outlineStyle, width: parseFloat(s.outlineWidth), shadow: s.boxShadow };
  });
  expect(outline.style !== "none" && outline.width > 0 || outline.shadow !== "none").toBe(true);
  await expectTargetsLargeEnough(page);
  await page.keyboard.press("Enter");
  await phase(page, "start");

  const startButton = page.locator("#note-reader-start");
  await expect(startButton).toBeFocused();
  await expect(startButton).toHaveAccessibleName("Start Note Reader");
  await expectTargetsLargeEnough(page);
});

test("keyboard: Try again is reachable in the error phase", async ({ page }) => {
  await setUp(page, { reject: "NotFoundError" });
  await page.locator("#note-reader-start").click();
  await phase(page, "error");
  const retry = page.locator("#note-reader-retry");
  await expect(retry).toBeFocused();
  await expect(retry).toHaveAccessibleName("Try again");
  await expectTargetsLargeEnough(page);
});

test("reduced motion: the well plays no animation or transition", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await setUp(page);
  await page.locator("#note-reader-start").click();
  await phase(page, "listening");
  await expect(page.locator("#note-reader-trail li")).toHaveText(["E2"], { timeout: 4000 });
  await setMicFrequency(page, 110);
  await expect(page.locator("#note-reader-trail li")).toHaveText(["E2", "A2"], { timeout: 4000 });
  const report = await page.locator("#note-reader").evaluate((root) => {
    const all = [root, ...Array.from(root.querySelectorAll("*"))];
    return {
      running: root.getAnimations({ subtree: true }).length,
      timed: all
        .filter((e) => {
          const s = getComputedStyle(e);
          return s.transitionDuration.split(",").some((d) => parseFloat(d) > 0) || s.animationName !== "none";
        })
        .map((e) => e.id || e.className),
    };
  });
  expect(report).toEqual({ running: 0, timed: [] });
});
