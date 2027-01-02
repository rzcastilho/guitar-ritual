import { test, expect, type Locator, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { installFakePlayer } from "../support/clip_player";
import { expectNoPageHScroll } from "../support/layout";
import { deleteAllPlans, loadStarterPlans, openGallery, publishPlan } from "../support/gallery";
import { openList, seedExercises } from "../support/exercises";
import { installFakeMicrophone } from "../support/microphone";
import { failNextLoad } from "../support/states";
import { openPlanBoard, openPlans, seedNamedPlan, seedPlan as seedPlanWithId } from "../support/plans";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";
import { emulateScheme, setStoredPreference, type Scheme } from "../support/theme";

// Issue #95 / spec 045: the local design-system conformance audit. Guards the layout decisions of
// the fixes (no overlap, one-line timer, one-row transport, centered dialogs, wrapping phone
// navigation, translated page titles) at 320, 768, 1440 and 1920 px, in both themes and both
// languages. Each user story adds its tests below the shared helpers.

test.use({ timezoneId: "America/Sao_Paulo" });

const WIDTHS = [320, 768, 1440, 1920] as const;
const SCHEMES: Scheme[] = ["light", "dark"];
const LANGUAGES = ["pt-BR", "en-US"] as const;
type Language = (typeof LANGUAGES)[number];

type Rect = { x: number; y: number; width: number; height: number; right: number; bottom: number };

/** The box of the first element matching `target`, relative to the viewport. */
async function rect(target: Locator): Promise<Rect> {
  return target.evaluate((e) => {
    const r = e.getBoundingClientRect();
    return { x: r.x, y: r.y, width: r.width, height: r.height, right: r.right, bottom: r.bottom };
  });
}

/** One box per line of the first element matching `target` (a wrapped label has one per line). */
async function clientRects(target: Locator): Promise<Rect[]> {
  return target.evaluate((e) =>
    Array.from(e.getClientRects()).map((r) => ({
      x: r.x,
      y: r.y,
      width: r.width,
      height: r.height,
      right: r.right,
      bottom: r.bottom,
    })),
  );
}

async function setViewport(page: Page, width: number, height = 900) {
  await page.setViewportSize({ width, height });
}

/** Switches the interface language from the open account menu and waits for it to apply. */
async function setLanguage(page: Page, language: Language) {
  await page.locator("#account-menu-trigger").click();
  await page.locator(`#language-option-${language}`).click();
  await expect(page.locator(`#language-option-${language}`)).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("html")).toHaveAttribute("lang", language);
  await page.keyboard.press("Escape");
}

/** Sets the stored theme preference from the open account menu. */
async function setTheme(page: Page, theme: Scheme) {
  await page.locator("#account-menu-trigger").click();
  await setStoredPreference(page, theme);
  await page.keyboard.press("Escape");
}


test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: TUESDAY_NOON });
  await installFakePlayer(page);
  await signInFresh(page);
});

test("the audit spec's helpers work: the signed-in plan page has no horizontal scroll", async ({ page }) => {
  await setViewport(page, 320);
  await page.goto("/plan");
  const box = await rect(page.locator("#main"));
  expect(box.width).toBeGreaterThan(0);
  expect((await clientRects(page.locator("#main"))).length).toBeGreaterThan(0);
  await expectNoPageHScroll(page);
});

// ---------------------------------------------------------------------------------------------
// User Story 1 (Contract § 2): readable, usable screens at every width.
// ---------------------------------------------------------------------------------------------

const BLOCK = { day: 2, count: 1, duration_minutes: 15, tools: ["metronome"] };

test.describe("H1, S1/D5: the gallery", () => {
  // Gallery data is global, so these run serially, from a known set of plans.
  test.describe.configure({ mode: "serial" });

  test.beforeEach(async ({ request }) => {
    await deleteAllPlans(request);
    await loadStarterPlans(request);
  });

  for (const width of [320, 768, 1440]) {
    test(`H1: a gallery exercise name sits above its description and keeps a 44 px hit area at ${width}px`, async ({ page }) => {
      await setViewport(page, width);
      await page.goto("/gallery/plans/pentatonic-starter");
      const rows = page.locator(".gallery-exercise-row");
      expect(await rows.count()).toBeGreaterThan(0);
      for (const row of await rows.all()) {
        const name = row.locator(".gallery-exercise-row-name");
        await name.scrollIntoViewIfNeeded();
        const description = row.locator(".gallery-exercise-row-meta");
        expect((await rect(name)).bottom).toBeLessThanOrEqual((await rect(description)).y + 0.5);

        const box = await rect(name);
        const hit = await name.evaluate((e, y) => document.elementFromPoint(e.getBoundingClientRect().x + 4, y) === e, box.y + box.height / 2 - 20);
        expect(hit, "the link answers 20 px above the text center").toBe(true);
      }
    });

    test(`S1/D5: the copy dialog is centered with an 8 px title gap at ${width}px`, async ({ page }) => {
      await setViewport(page, width);
      await page.goto("/gallery/plans/pentatonic-starter");
      await expect(page.locator(".phx-connected").first()).toBeVisible();
      await page.locator("#gallery-copy").click();
      await expect(page.locator("#gallery-copy-question")).toBeVisible();
      await expectCenteredDialog(page, "#gallery-copy-question", false);
    });
  }
});

/** Opens the dialog the way the app does (`showModal()`) and measures it against the viewport. */
async function expectCenteredDialog(page: Page, selector: string, open = true) {
  const dialog = page.locator(selector);
  if (open) await dialog.evaluate((d) => (d as HTMLDialogElement).showModal());
  const box = await rect(dialog);
  // The box a fixed element fills: the reserved scrollbar gutter (`scrollbar-gutter: stable`) is outside it.
  const viewport = await page.evaluate(() => {
    const probe = document.createElement("i");
    probe.style.cssText = "position:fixed;inset:0;visibility:hidden";
    document.body.append(probe);
    const { width, height } = probe.getBoundingClientRect();
    probe.remove();
    return { width, height };
  });
  expect(Math.abs(box.x + box.width / 2 - viewport.width / 2)).toBeLessThanOrEqual(2);
  expect(Math.abs(box.y + box.height / 2 - viewport.height / 2)).toBeLessThanOrEqual(2);
  expect(await dialog.evaluate((d) => getComputedStyle(d, "::backdrop").backgroundColor)).toBe(
    await page.evaluate(() => {
      const probe = document.createElement("i");
      probe.style.backgroundColor = "var(--fm-color-bg-scrim)";
      document.body.append(probe);
      const color = getComputedStyle(probe).backgroundColor;
      probe.remove();
      return color;
    }),
  );
  const gap = (await rect(dialog.locator(".confirm-dialog-text"))).y - (await rect(dialog.locator(".confirm-dialog-title"))).bottom;
  expect(Math.round(gap)).toBe(8);
}

for (const width of [320, 768, 1440]) {
  test(`S1: the unsaved-changes dialog of the exercise editor is centered at ${width}px`, async ({ page }) => {
    await setViewport(page, width);
    await page.goto("/exercises/new");
    await expectCenteredDialog(page, "#unsaved-changes-dialog");
  });
}

for (const language of LANGUAGES) {
  for (const width of [320, 340, 360]) {
    test(`M1, M2: the timer is one line and the transport one row at ${width}px (${language})`, async ({ page }) => {
      await setViewport(page, width);
      await seedPlan(page, [BLOCK]);
      await openPractice(page);
      await setLanguage(page, language);

      const timer = page.locator("#practice-timer");
      expect((await clientRects(timer)).length).toBe(1);
      const style = await timer.evaluate((e) => ({ size: parseFloat(getComputedStyle(e).fontSize), height: e.getBoundingClientRect().height }));
      expect(style.size).toBe(width < 360 ? 72 : 96);
      expect(style.height).toBeLessThanOrEqual(style.size * 1.2 + 0.5);

      const tops: number[] = [];
      for (const id of ["#practice-prev", "#practice-start", "#practice-next"]) {
        const box = await rect(page.locator(id));
        expect(box.width, `${id} width`).toBeGreaterThanOrEqual(44);
        expect(box.height, `${id} height`).toBeGreaterThanOrEqual(44);
        tops.push(box.y);
      }
      // Previous and Next are the same size; Start is taller, so compare the vertical centers.
      const centers: number[] = [];
      for (const id of ["#practice-prev", "#practice-start", "#practice-next"]) {
        const box = await rect(page.locator(id));
        centers.push(box.y + box.height / 2);
      }
      expect(Math.max(...centers) - Math.min(...centers)).toBeLessThanOrEqual(1);
      await expectNoPageHScroll(page);
    });
  }
}

test("M23: the phone navigation wraps inside the viewport on every signed-in route", async ({ page }) => {
  await setViewport(page, 320);
  for (const route of ["/plan", "/plans", "/practice", "/progress", "/exercises", "/gallery"]) {
    await page.goto(route);
    const list = page.locator("#main-nav .main-nav-list");
    const links = await list.locator("a").evaluateAll((as) =>
      as.map((a) => {
        const r = a.getBoundingClientRect();
        return { x: r.x, right: r.right };
      }),
    );
    expect(links.length, route).toBeGreaterThan(0);
    for (const link of links) {
      expect(link.x, route).toBeGreaterThanOrEqual(0);
      expect(link.right, route).toBeLessThanOrEqual(320);
    }
    expect(await list.evaluate((e) => e.scrollWidth === e.clientWidth), `${route} does not scroll sideways`).toBe(true);
    expect(await list.locator("[aria-current='page']").count()).toBeLessThanOrEqual(1);
  }
});

for (const language of LANGUAGES) {
  test(`M14: the progress chart labels stay on one line and the bars share a baseline (${language})`, async ({ page }) => {
    await setViewport(page, 320);
    await page.goto("/progress");
    await setLanguage(page, language);
    await expect(page.locator("#progress-stats")).toBeVisible();
    const labels = page.locator(".progress-day-label");
    expect(await labels.count()).toBe(7);
    for (const label of await labels.all()) expect((await clientRects(label)).length).toBe(1);
    const bottoms = await page.locator(".progress-day-bar").evaluateAll((bars) => bars.map((b) => b.getBoundingClientRect().bottom));
    expect(Math.max(...bottoms) - Math.min(...bottoms)).toBeLessThanOrEqual(1);
  });
}

for (const width of [320, 768]) {
  test(`L4: a block's category name is not broken inside a word at ${width}px`, async ({ page }) => {
    await setViewport(page, width);
    await seedPlan(page, [{ ...BLOCK, day: 1 }]);
    await openPlanBoard(page);
    const names = page.locator(".plan-block-category > span:not(.category-marker)");
    expect(await names.count()).toBeGreaterThan(0);
    for (const name of await names.all()) expect((await clientRects(name)).length).toBe(1);
  });
}

test("P1: a 60-character unbroken plan name does not widen the page at 320px", async ({ page }) => {
  await setViewport(page, 320);
  await seedNamedPlan(page, { name: "W".repeat(60) });
  await openPlans(page);
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(320);
});

// ---------------------------------------------------------------------------------------------
// User Story 2 (Contract § 3): consistent buttons, one primary action, honest states.
// ---------------------------------------------------------------------------------------------

/** The computed color of `var(--fm-color-<token>)`, resolved in the page. */
async function tokenColor(page: Page, token: string): Promise<string> {
  return page.evaluate((name) => {
    const probe = document.createElement("i");
    probe.style.backgroundColor = `var(--fm-color-${name})`;
    document.body.append(probe);
    const color = getComputedStyle(probe).backgroundColor;
    probe.remove();
    return color;
  }, token);
}

test("M4: both microphone permission buttons are secondary and share a top", async ({ page }) => {
  await setViewport(page, 1440);
  await installFakeMicrophone(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner", "recorder"] }]);
  await openPractice(page);
  const tuner = page.locator("#tuner-allow");
  const recorder = page.locator("#recorder-allow");
  await expect(tuner).toBeVisible();
  await expect(recorder).toBeVisible();
  await expect(tuner).toHaveClass(/secondary-button/);
  await expect(recorder).toHaveClass(/secondary-button/);
  expect(Math.abs((await rect(tuner)).y - (await rect(recorder)).y)).toBeLessThanOrEqual(1);
});

for (const width of [320, 1440]) {
  test(`L16: a refused microphone shows an aria-hidden warning icon in the tuner and the recorder at ${width}px`, async ({ page }) => {
    await setViewport(page, width);
    await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
    await installFakeMicrophone(page, { reject: "NotAllowedError" });
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, tools: ["tuner", "recorder"] }]);
    await openPractice(page);
    await page.locator("#tuner-start").click();
    await page.locator("#recorder-start").click();
    for (const selector of ["#tuner-error .notice-icon", "#recorder-error .notice-icon"]) {
      await expect(page.locator(selector)).toHaveAttribute("aria-hidden", "true");
    }
  });
}

test("M18: hovering the publication actions never turns the background to the accent", async ({ page, request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
  await setViewport(page, 1440);
  const planId = await seedPlanWithId(page, [{ day: 1, count: 1, duration_minutes: 20 }], { name: "Audit plan" });
  await publishPlan(page, planId, { title: `Audit ${Date.now()}` });
  await page.goto(`/plan/${planId}`);
  const accent = await tokenColor(page, "accent-default");
  const expected = { "#plan-update-publication": await tokenColor(page, "bg-selected"), "#plan-withdraw": await tokenColor(page, "bg-raised") };
  for (const [selector, background] of Object.entries(expected)) {
    const button = page.locator(selector);
    await button.hover();
    // The background eases in; wait for the final color.
    await expect.poll(() => button.evaluate((e) => getComputedStyle(e).backgroundColor), { message: selector }).toBe(background);
    expect(await button.evaluate((e) => getComputedStyle(e).backgroundColor), selector).not.toBe(accent);
  }
});

test("M16: a failed Progress load shows the shared failure block and no stats", async ({ page }) => {
  await failNextLoad(page, "progress");
  await page.goto("/progress");
  const failed = page.locator("#progress-load-failed");
  await expect(failed).toHaveClass(/load-failed/);
  await expect(failed.locator(".load-failed-title")).toHaveCSS("font-weight", "600");
  await expect(failed.locator(".load-failed-text")).toBeVisible();
  const retry = failed.locator(".secondary-button");
  await expect(retry).toHaveText(/Tentar de novo/);
  await expect(page.locator(".progress-stat")).toHaveCount(0);
  await expect(page.locator("#progress-practice-today")).toHaveCount(0);
  await retry.click();
  await expect(page.locator("#progress-stats")).toBeVisible();
});

test("M8: a failed Exercises load leaves no group and no empty message in the page", async ({ page }) => {
  await failNextLoad(page, "exercises");
  await page.goto("/exercises");
  await expect(page.locator("#exercises-load-failed")).toBeVisible();
  for (const selector of ["#exercises", "#exercises-empty", ".exercise-group-empty"]) {
    await expect(page.locator(selector), selector).toHaveCount(0);
  }
});

test("M20: renaming a plan opens a bordered input in the name's place with a secondary Save", async ({ page }) => {
  await setViewport(page, 1440);
  const id = await seedNamedPlan(page, { name: "Rename me" });
  await openPlans(page);
  const actions = page.locator(`#plans-open-${id}`);
  const before = (await rect(actions)).x;
  await page.locator(`#plans-rename-${id}`).click();
  const input = page.locator(`#plans-rename-form-${id}-name`);
  await expect(input).toBeVisible();
  expect(await input.evaluate((e) => parseFloat(getComputedStyle(e).borderTopWidth))).toBeGreaterThanOrEqual(1);
  expect(await input.evaluate((e) => getComputedStyle(e).borderTopColor)).toBe(
    await page.evaluate(() => {
      const probe = document.createElement("i");
      probe.style.borderTop = "1px solid var(--fm-color-border-control)";
      document.body.append(probe);
      const color = getComputedStyle(probe).borderTopColor;
      probe.remove();
      return color;
    }),
  );
  const label = page.locator(`label[for='plans-rename-form-${id}-name']`);
  expect(Math.round((await rect(input)).y - (await rect(label)).bottom)).toBe(8);
  await expect(page.locator(`#plans-rename-form-${id} button[type='submit']`)).toHaveClass(/secondary-button/);
  expect(await page.locator(".primary-button:visible").evaluateAll((all) => all.filter((e) => getComputedStyle(e).backgroundColor !== "rgba(0, 0, 0, 0)").length)).toBeLessThanOrEqual(1);
  expect(Math.abs((await rect(actions)).x - before)).toBeLessThanOrEqual(1);
});

test("M21: the first press on a plan's Delete keeps the button in place and the second press deletes", async ({ page }) => {
  await setViewport(page, 1440);
  const id = await seedNamedPlan(page, { name: "Delete me" });
  await openPlans(page);
  const button = page.locator(`#plans-delete-${id}`);
  const before = await rect(button);
  await button.click();
  await expect(button).toHaveAttribute("data-state", "armed");
  await expect(button).toHaveAttribute("data-ready", "true");
  await expect(page.locator(`#plans-delete-hint-${id}`)).not.toBeEmpty();
  await expect(button).toHaveAttribute("aria-describedby", `plans-delete-hint-${id}`);
  const after = await rect(button);
  expect(Math.abs(after.x - before.x)).toBeLessThanOrEqual(1);
  expect(Math.abs(after.y - before.y)).toBeLessThanOrEqual(1);
  await page.mouse.click(before.x + 2, before.y + before.height / 2);
  await expect(page.locator(`#plans-delete-${id}`)).toHaveCount(0);
});

for (const width of [320, 1440]) {
  test(`L17: the offline banner box sits on the container's content edges at ${width}px`, async ({ page, context }) => {
    await setViewport(page, width);
    await page.goto("/practice");
    await expect(page.locator(".phx-connected").first()).toBeVisible();
    await context.setOffline(true);
    const box = page.locator("#offline-banner .offline-banner-box");
    await expect(box).toBeVisible();
    const edges = await page.evaluate(() => {
      const main = document.querySelector("#main") as HTMLElement;
      const style = getComputedStyle(main);
      const r = main.getBoundingClientRect();
      return { left: r.left + parseFloat(style.paddingLeft), right: r.right - parseFloat(style.paddingRight) };
    });
    const bounds = await rect(box);
    expect(Math.abs(bounds.x - edges.left)).toBeLessThanOrEqual(1);
    expect(Math.abs(bounds.right - edges.right)).toBeLessThanOrEqual(1);
    await context.setOffline(false);
  });
}

// ---------------------------------------------------------------------------------------------
// User Story 3 (Contract § 4): composed screens follow the documented components.
// ---------------------------------------------------------------------------------------------

/** A computed style value of the first element matching `target`. */
async function style(target: Locator, property: string): Promise<string> {
  return target.evaluate((e, name) => getComputedStyle(e).getPropertyValue(name), property);
}

/** The computed colors of `var(--fm-color-<token>)` for each token. */
async function tokenColors(page: Page, tokens: string[]): Promise<string[]> {
  return Promise.all(tokens.map((token) => tokenColor(page, token)));
}

const centerY = (box: Rect) => box.y + box.height / 2;

test("M3, M5: practice tool wells use the documented well and rectangular step and string buttons", async ({ page }) => {
  await setViewport(page, 1440);
  await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
  await installFakeMicrophone(page);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["metronome", "tuner", "recorder"] }]);
  await openPractice(page);
  await page.locator("#tuner-start").click();
  await expect(page.locator("#tuner-strings")).toBeVisible();
  const wells = page.locator(".practice-tool-well");
  await expect(wells).toHaveCount(3);
  const [bgPage, bgRaised, borderSubtle] = await tokenColors(page, ["bg-page", "bg-raised", "border-subtle"]);
  for (const well of await wells.all()) {
    expect(await style(well, "background-color")).toBe(bgPage);
    expect(await style(well, "border-top-color")).toBe(borderSubtle);
    expect(await style(well, "border-top-width")).toBe("1px");
    expect(await style(well, "border-top-left-radius")).toBe("12px");
    expect(await style(well, "padding-top")).toBe("20px");
    expect(await style(well, "padding-left")).toBe("20px");
  }
  const boxes = await Promise.all((await wells.all()).map(rect));
  const row = boxes.filter((b) => Math.abs(b.y - boxes[0].y) <= 1).sort((a, b) => a.x - b.x);
  for (let i = 1; i < row.length; i++) expect(Math.round(row[i].x - row[i - 1].right)).toBe(16);
  for (const b of boxes.filter((b) => b.y > boxes[0].y + 1)) expect(Math.round(b.y - Math.max(...boxes.filter((o) => o.y < b.y).map((o) => o.bottom)))).toBe(16);

  const head = page.locator(".practice-tools-head");
  const title = await rect(head.locator("h2"));
  const note = await rect(head.locator(".practice-tools-note"));
  expect(Math.abs(centerY(title) - centerY(note))).toBeLessThanOrEqual(2);
  expect(note.x).toBeGreaterThan(title.right);

  for (const selector of [".metronome-step", ".tuner-string:not([aria-pressed='true'])"]) {
    const control = page.locator(selector).first();
    expect(await style(control, "border-top-left-radius"), selector).toBe("10px");
    expect(await style(control, "background-color"), selector).toBe(bgRaised);
  }
});

for (const width of [1440, 1920]) {
  test(`M6: the clip player fills the material card at ${width}px`, async ({ page }) => {
    await setViewport(page, width);
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, clips: [{ video_id: "dQw4w9WgXcQ", start: 0, end: 30, name: "Solo" }] }]);
    await openPractice(page);
    const player = page.locator("#practice-material .clip-player").first();
    await expect(player).toBeVisible();
    const content = await page.locator("#practice-material").evaluate((card) => {
      const s = getComputedStyle(card);
      return card.getBoundingClientRect().width - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight) - parseFloat(s.borderLeftWidth) - parseFloat(s.borderRightWidth);
    });
    expect(Math.abs((await rect(player)).width - content)).toBeLessThanOrEqual(1);
  });
}

test("M7: the practice no-plan state is a card with the sentence in secondary text and one primary link", async ({ page }) => {
  await setViewport(page, 1440);
  await page.goto("/practice");
  const card = page.locator("#practice-no-plan");
  await expect(card).toHaveClass(/card/);
  expect(await style(card, "border-top-left-radius")).toBe("14px");
  const [secondary] = await tokenColors(page, ["text-secondary"]);
  const sentence = card.locator("p");
  expect(await style(sentence, "color")).toBe(secondary);
  await expect(page.locator("#practice-no-plan-link")).toHaveClass(/primary-button/);
  await expect(page.locator(".primary-button:visible")).toHaveCount(1);
});

test("L15: the practice header and the tempo log follow the documented spacing", async ({ page }) => {
  await setViewport(page, 1440);
  await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["metronome"], instructions: "Play slowly." }]);
  await openPractice(page);
  const h1 = await rect(page.locator("#practice-heading"));
  const meta = await rect(page.locator("#practice-meta"));
  expect(Math.abs(meta.y - h1.bottom - 6)).toBeLessThanOrEqual(1);
  const [secondary] = await tokenColors(page, ["text-secondary"]);
  expect(await style(page.locator("#practice-instructions"), "color")).toBe(secondary);
  const heading = page.locator("#tempo-log-heading");
  await expect(heading).toHaveText(/^Registro de andamento/);
  const headingBox = await rect(heading);
  const add = await rect(page.locator("#tempo-log-add"));
  expect(Math.abs(centerY(headingBox) - centerY(add))).toBeLessThanOrEqual(2);
  expect(add.x).toBeGreaterThan(headingBox.right);
});

test("M13, M15: the progress cards, chart and tempo rows carry the documented values", async ({ page }) => {
  await setViewport(page, 1440);
  await page.goto("/progress");
  await expect(page.locator("#progress-stats")).toBeVisible();
  const [surface, tertiary, borderDefault] = await tokenColors(page, ["bg-surface", "text-tertiary", "border-default"]);

  const stat = page.locator(".progress-stat").first();
  expect(await style(stat, "background-color")).toBe(surface);
  expect(await style(stat, "border-top-left-radius")).toBe("14px");
  expect(await style(stat, "padding-top")).toBe("20px");
  const value = page.locator(".progress-stat-value").first();
  expect(await style(value, "font-size")).toBe("36px");
  expect(await style(value, "font-weight")).toBe("600");
  const week = page.locator("#progress-week");
  expect(await style(week, "background-color")).toBe(surface);
  expect(await style(week, "border-top-left-radius")).toBe("14px");
  expect(await style(week, "padding-top")).toBe("24px");

  const header = await rect(page.locator("#progress-page-header"));
  const next = await page.locator("#progress-page-header + *").evaluate((e) => e.getBoundingClientRect().top);
  expect(Math.round(next - header.bottom)).toBe(24);

  const bar = page.locator(".progress-day-bar").first();
  expect((await rect(bar)).width).toBe(24);
  expect(await style(bar, "border-top-left-radius")).toBe("4px");
  expect(await style(bar, "border-bottom-left-radius")).toBe("0px");
  expect(await style(page.locator(".progress-chart-baseline").first(), "border-bottom-color")).toBe(borderDefault);

  const row = page.locator(".progress-row").first();
  const latest = row.locator(".progress-row-latest");
  expect(await style(latest, "font-size")).toBe("18px");
  expect(await style(latest, "font-weight")).toBe("600");
  const target = row.locator(".progress-row-target");
  expect(await style(target, "font-size")).toBe("13px");
  expect(await style(target, "color")).toBe(tertiary);
  expect((await rect(row.locator(".progress-row-bar"))).height).toBe(8);
  const note = row.locator(".progress-row-note");
  expect(await style(note, "font-size")).toBe("13px");
  expect(await style(note, "color")).toBe(tertiary);
});

test("M11: the fretboard card is 28 below the chord section", async ({ page }) => {
  await setViewport(page, 1440);
  await page.goto("/exercises/new");
  await expect(page.locator("#chord-box")).toBeVisible();
  const chords = await rect(page.locator("#exercise-chords"));
  const fretboard = await rect(page.locator("#exercise-fretboard"));
  expect(Math.abs(fretboard.y - chords.bottom - 28)).toBeLessThanOrEqual(1);
});

test("M22: the gallery source filter has the segmented control of the exercise origin filter", async ({ page }) => {
  await setViewport(page, 1440);
  await seedExercises(page, 2);
  await openList(page);
  const read = (track: Locator, item: Locator) =>
    Promise.all([style(track, "background-color"), style(track, "border-top-width"), style(item, "border-top-left-radius"), style(item, "border-top-width")]);
  const origin = await read(page.locator("#exercise-origin-filter"), page.locator("#exercise-origin-filter .segmented-option").first());
  await openGallery(page);
  const source = page.locator("#gallery-source");
  await expect(source).toHaveClass(/segmented-rect/);
  expect(await read(source, source.locator(".segmented-option").first())).toEqual(origin);
});

for (const width of [1440, 1920]) {
  test(`M17: the plan title block keeps 480px or more with an 80-character name at ${width}px`, async ({ page }) => {
    await setViewport(page, width);
    await seedNamedPlan(page, { name: "Plano ".padEnd(80, "w") });
    await openPlanBoard(page);
    expect((await rect(page.locator("#plan-header .page-header-main"))).width).toBeGreaterThanOrEqual(480);
  });
}

// User Story 4: Low findings (contracts/ui-contract.md § 5).

test("L1: every top bar is as high at 1440 px (the public pages too)", async ({ page }) => {
  await setViewport(page, 1440);
  const heights: number[] = [];
  for (const path of ["/plan", "/terms", "/privacy", "/offline", "/no-such-page"]) {
    await page.goto(path);
    heights.push((await rect(page.locator("#top-bar, #landing-top-bar").first())).height);
  }
  await page.context().clearCookies();
  for (const path of ["/", "/sign-in"]) {
    await page.goto(path);
    heights.push((await rect(page.locator("#top-bar, #landing-top-bar").first())).height);
  }
  for (const h of heights) expect(Math.abs(h - heights[0])).toBeLessThanOrEqual(1);
});

test("L2: the brand symbol starts at the container's left edge at 320 px", async ({ page }) => {
  await setViewport(page, 320);
  for (const path of ["/plan", "/terms", "/offline"]) {
    await page.goto(path);
    const symbol = await rect(page.locator("#top-bar .brand-symbol").first());
    expect(Math.abs(symbol.x - 16)).toBeLessThanOrEqual(1);
  }
  await page.context().clearCookies();
  for (const path of ["/sign-in", "/"]) {
    await page.goto(path);
    const symbol = await rect(page.locator("#top-bar .brand-symbol, #landing-top-bar .brand-symbol").first());
    expect(Math.abs(symbol.x - 16)).toBeLessThanOrEqual(1);
  }
});

test("L3: at 768 px the account trigger shares the brand's row on /plan", async ({ page }) => {
  await setViewport(page, 768);
  await seedNamedPlan(page, { name: "Trilha" });
  await openPlanBoard(page);
  const brand = await rect(page.locator("#top-bar .brand-lockup"));
  const account = await rect(page.locator("#account-menu-trigger"));
  expect(Math.abs(centerY(brand) - centerY(account))).toBeLessThanOrEqual(2);
});

test("L5, L7: the published plan's aside items share a center and library icons take the text color", async ({ page, request }) => {
  await deleteAllPlans(request);
  await loadStarterPlans(request);
  await setViewport(page, 1440);
  const planId = await seedPlanWithId(page, [{ day: 1, count: 1, duration_minutes: 20 }], { name: "Aside plan" });
  await publishPlan(page, planId, { title: `Aside ${Date.now()}` });
  await page.goto(`/plan/${planId}`);
  const ids = ["#plan-published-link", "#plan-published", "#plan-update-publication", "#plan-withdraw", "#practice-today"];
  // With the reach tag and its action (059) the aside may take more than one row: the items of a
  // row share a center, and boxes that overlap vertically are on the same row.
  const boxes = [];
  for (const id of ids) boxes.push(await rect(page.locator(id)));
  for (const a of boxes) {
    for (const b of boxes) {
      if (a.y < b.bottom && b.y < a.bottom) expect(Math.abs(centerY(a) - centerY(b))).toBeLessThanOrEqual(1);
    }
  }
  const icon = page.locator(".library-item-icon").first();
  await expect(icon).toBeVisible();
  const row = icon.locator("xpath=ancestor::*[contains(@class,'library-item')][1]");
  expect(await style(icon, "color")).toBe(await style(row, "color"));
});

for (const width of [768, 320]) {
  test(`L8: the library sits above the week on /plan at ${width} px`, async ({ page }) => {
    await setViewport(page, width);
    await seedNamedPlan(page, { name: "Ordem" });
    await openPlanBoard(page);
    expect(await page.evaluate(() => !!(document.querySelector("#plan-library")!.compareDocumentPosition(document.querySelector("#plan-main")!) & Node.DOCUMENT_POSITION_FOLLOWING))).toBe(true);
    expect((await rect(page.locator("#plan-library"))).y).toBeLessThan((await rect(page.locator("#plan-main"))).y);
  });
}

test("L9: the My plans title sits within 8 px of its back link", async ({ page }) => {
  await setViewport(page, 1440);
  await openPlans(page);
  const back = await rect(page.locator("#plans-back span").last());
  const title = await rect(page.locator("#plans-heading"));
  expect(title.y - back.bottom).toBeLessThanOrEqual(8);
});

test("L11, L13: editor label gaps are 8 px and the tablature status is 14 px", async ({ page }) => {
  await setViewport(page, 1440);
  await page.goto("/exercises/new");
  await expect(page.locator("#chord-box")).toBeVisible();
  const legend = await rect(page.locator("#exercise-category legend"));
  const chip = await rect(page.locator("#exercise-category .category-option").first());
  expect(Math.abs(chip.y - legend.bottom - 8)).toBeLessThanOrEqual(1);
  const label = await rect(page.locator("#chord-fret-label"));
  const row = await rect(page.locator("#chord-fret .chord-fret-row"));
  expect(Math.abs(row.y - label.bottom - 8)).toBeLessThanOrEqual(1);
  expect(await style(page.locator("#tablature-status"), "font-size")).toBe("14px");
  for (const quick of await page.locator(".degree-quick").all()) {
    expect(await style(quick, "border-top-left-radius")).toBe("999px");
  }
});

test("L12: the chord added line is a success confirmation", async ({ page }) => {
  await setViewport(page, 1440);
  await page.goto("/exercises/new");
  await expect(page.locator("#chord-box")).toBeVisible();
  await page.locator("#chord-shape-0").click();
  await page.locator("#chord-add").click();
  const added = page.locator("#chord-added");
  await expect(added).toBeVisible();
  const [success] = await tokenColors(page, ["text-success"]);
  expect(await style(added, "color")).toBe(success);
  expect(await style(added, "font-size")).toBe("14px");
  expect(await style(added, "font-weight")).toBe("400");
});

test("L14: the exercise row dot sits on the name's first line and the origin control is one row at 320 px", async ({ page }) => {
  await setViewport(page, 320);
  await seedExercises(page, 2);
  await openList(page);
  const row = page.locator(".exercise-row").first();
  const dot = await rect(row.locator(".exercise-row-dot"));
  const lines = await clientRects(row.locator(".exercise-row-name"));
  expect(Math.abs(centerY(dot) - centerY(lines[0]))).toBeLessThanOrEqual(2);
  const options = await page.locator("#exercise-origin-filter .segmented-option").all();
  const ys = await Promise.all(options.map(async (o) => (await rect(o)).y));
  for (const y of ys) expect(Math.abs(y - ys[0])).toBeLessThanOrEqual(1);
});

for (const path of ["/account/export", "/account/delete"]) {
  test(`L20: ${path} has a 6 px icon-to-text gap`, async ({ page }) => {
    await setViewport(page, 1440);
    await page.goto(path);
    const button = page.locator("main button:has(svg, [class*='hero-']), main .primary-button:has([class*='hero-'])").first();
    await expect(button).toBeVisible();
    expect(await button.evaluate((e) => getComputedStyle(e).columnGap)).toBe("6px");
    if (path === "/account/delete") {
      const field = await rect(page.locator("#account-delete-confirmation"));
      const hint = await rect(page.locator("#account-delete-confirmation-hint"));
      const label = await rect(page.locator("#account-delete-confirmation-label"));
      expect(Math.abs(hint.y - field.bottom - 8)).toBeLessThanOrEqual(1);
      expect(Math.abs(field.y - label.bottom - 8)).toBeLessThanOrEqual(1);
    }
  });
}

// US5 / SC-008: axe A/AA finds no violation on the views the audit changed, in both themes.
const WCAG = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"];

async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(WCAG).analyze();
  expect(results.violations).toEqual([]);
}

for (const scheme of SCHEMES) {
  test(`axe A/AA: /progress has no violations (${scheme})`, async ({ page }) => {
    await emulateScheme(page, scheme);
    await setViewport(page, 1440);
    await page.goto("/progress");
    await expect(page.locator("h1")).toBeVisible();
    await expectNoViolations(page);
  });

  test(`axe A/AA: /plans with the rename form open has no violations (${scheme})`, async ({ page }) => {
    await emulateScheme(page, scheme);
    await setViewport(page, 1440);
    const id = await seedNamedPlan(page, { name: "Axe rename" });
    await openPlans(page);
    await page.locator(`#plans-rename-${id}`).click();
    await expect(page.locator(`#plans-rename-form-${id}-name`)).toBeVisible();
    await expectNoViolations(page);
  });

  test(`axe A/AA: /practice with the tools on has no violations (${scheme})`, async ({ page }) => {
    await emulateScheme(page, scheme);
    await setViewport(page, 1440);
    await page.addInitScript(() => localStorage.setItem("fretmonk:tuner:explained", "1"));
    await installFakeMicrophone(page);
    await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 10, tools: ["metronome", "tuner", "recorder"] }]);
    await openPractice(page);
    await expect(page.locator(".practice-tool-well")).toHaveCount(3);
    await expectNoViolations(page);
  });
}
