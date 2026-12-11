import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { FOUNDATION_SCREENS, SIGNED_OUT_SCREENS } from "../support/screens";

// 010 US1-1/US1-2 (dark, forced with data-theme) and 011 US1 (light): every screen follows its theme and the accent is only used for its allowed roles.
const PAGE = "rgb(20, 21, 28)";
const SURFACE = "rgb(28, 29, 39)";
const RAISED = "rgb(35, 37, 50)";
const ACCENT = "rgb(165, 168, 255)";
const LIGHT_PAGE = "rgb(244, 244, 248)";
const LIGHT_SURFACE = "rgb(255, 255, 255)";
const LIGHT_RAISED = "rgb(236, 236, 242)";

// Allowed fills of the accent (contracts/styles.md § 6): primary action, selected, progress, pick dot.
// The video overlay play button is the one other accent fill (019 FR-019, ui-contract § 3).
const ACCENT_ALLOWED = [
  ".primary-button",
  ".clip-media-button",
  ".practice-primary",
  ".fb-legend-swatch",
  ".action-link",
  "[aria-pressed='true']",
  "[aria-checked='true']",
  "[aria-selected='true']",
  "[aria-current]",
  "progress",
  "[role='progressbar']",
  ".progress-fill",
  ".brand-symbol",
  ".brand-symbol *",
  // 013 ui-sign-in.md: info notice border and the feature icons use accent.default.
  ".notice-info",
  "#sign-in-features .feature-icon",
  "input:checked",
  ".category-option:has(input:checked)",
  ".clip-loop-input:checked + .clip-loop-switch",
  ".clip-loop-switch",
  // Category marks use the category palette, whose technique hue equals the accent value.
  ".category-marker",
  ".category-badge",
  ".practice-swatch",
  ".plan-block-marker",
];

// The dark values are forced with `data-theme="dark"`: with no attribute the page follows the system.
async function open(page: Page, path: string, theme: "dark" | "light" = "dark") {
  await page.goto(path);
  await page.locator("h1").first().waitFor();
  // Transitions stay off (data-theme-switching) so no color is read mid-animation after the swap.
  await page.evaluate((t) => {
    document.documentElement.setAttribute("data-theme-switching", "");
    document.documentElement.setAttribute("data-theme", t);
  }, theme);
}

// The sign-in screen is shown signed out; the other four need a session.
async function openScreen(page: Page, screen: (typeof FOUNDATION_SCREENS)[number]) {
  if (screen.path !== "/sign-in") await signIn(page);
  await open(page, screen.path);
}

for (const screen of FOUNDATION_SCREENS) {
  test(`${screen.name} is dark`, async ({ page }) => {
    await openScreen(page, screen);
    const colors = await page.evaluate(() => {
      const bg = (el: Element) => getComputedStyle(el).backgroundColor;
      return { body: bg(document.body) };
    });
    expect(colors.body).toBe(PAGE);
  });

  test(`${screen.name} has no light surface`, async ({ page }) => {
    await openScreen(page, screen);
    const light = await page.evaluate(() => {
      const luminance = (rgb: string) => {
        const m = rgb.match(/rgba?\((\d+), (\d+), (\d+)(?:, ([\d.]+))?\)/);
        if (!m) return 0;
        if (m[4] !== undefined && Number(m[4]) === 0) return 0;
        return (0.2126 * Number(m[1]) + 0.7152 * Number(m[2]) + 0.0722 * Number(m[3])) / 255;
      };
      return [...document.querySelectorAll("body *")]
        .filter((el) => luminance(getComputedStyle(el).backgroundColor) > 0.6)
        // Icon glyphs and the ♯ / ♭ accidentals (#52) are painted with currentColor through a mask, so they are not surfaces. Inverse (light) provider button and accent-filled primary actions are the allowed light fills.
        .filter((el) => !el.matches(".google-button, .primary-button, .clip-media-button, .practice-primary, .action-link, .segmented-option[aria-pressed=\"true\"], .tool-toggle[aria-pressed=\"true\"], .brand-symbol *, .category-marker, .category-badge, .practice-swatch, .fb-legend-swatch, .accidental, [class*=\"hero-\"]"))
        .map((el) => `${el.tagName.toLowerCase()}.${el.className}`);
    });
    expect(light).toEqual([]);
  });
}

test("the dark surfaces use the page, surface and raised tokens", async ({ page }) => {
  await signIn(page);
  await open(page, "/exercises/new");
  const backgrounds = await page.evaluate(() =>
    [...new Set([...document.querySelectorAll("body, body *")].map((el) => getComputedStyle(el).backgroundColor))],
  );
  expect(backgrounds).toContain(PAGE);
  expect([SURFACE, RAISED].some((color) => backgrounds.includes(color))).toBe(true);
});

test("the light values apply with data-theme=light", async ({ page }) => {
  await signIn(page);
  await open(page, "/exercises/new", "light");
  const backgrounds = await page.evaluate(() =>
    [...new Set([...document.querySelectorAll("body, body *")].map((el) => getComputedStyle(el).backgroundColor))],
  );
  expect(backgrounds).toContain(LIGHT_PAGE);
  expect(backgrounds).toContain(LIGHT_SURFACE);
  expect(backgrounds).toContain(LIGHT_RAISED);
});

test("an explicit dark theme ignores a light OS preference", async ({ page }) => {
  await signIn(page);
  await page.emulateMedia({ colorScheme: "light" });
  for (const path of ["/plan", "/exercises"]) {
    await open(page, path, "dark");
    expect(await page.evaluate(() => getComputedStyle(document.body).backgroundColor)).toBe(PAGE);
  }
});

for (const scheme of ["dark", "light"] as const) {
  test(`signed-out pages follow an emulated ${scheme} color scheme`, async ({ page }) => {
    await page.emulateMedia({ colorScheme: scheme });
    for (const { name, path } of SIGNED_OUT_SCREENS) {
      await page.goto(path);
      expect(await page.evaluate(() => getComputedStyle(document.body).backgroundColor), name).toBe(
        scheme === "dark" ? PAGE : LIGHT_PAGE,
      );
    }
  });
}

for (const screen of FOUNDATION_SCREENS) {
  test(`${screen.name} uses the accent only for allowed roles`, async ({ page }) => {
    await openScreen(page, screen);
    const offenders = await page.evaluate(
      ({ accent, allowed }) =>
        [...document.querySelectorAll("body, body *")]
          .filter((el) => {
            const style = getComputedStyle(el);
            const border = ["Top", "Right", "Bottom", "Left"].some((side) => {
              const s = style.getPropertyValue(`border-${side.toLowerCase()}-style`);
              const w = parseFloat(style.getPropertyValue(`border-${side.toLowerCase()}-width`));
              return s !== "none" && w > 0 && style.getPropertyValue(`border-${side.toLowerCase()}-color`) === accent;
            });
            return (style.backgroundColor === accent || border) && !el.matches(allowed.join(","));
          })
          .map((el) => `${el.tagName.toLowerCase()}#${el.id}.${el.className}`),
      { accent: ACCENT, allowed: ACCENT_ALLOWED },
    );
    expect(offenders).toEqual([]);
  });
}
