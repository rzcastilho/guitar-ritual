import { test, expect, type Page } from "@playwright/test";
import { signIn } from "../support/auth";
import { installFakePlayer } from "../support/clip_player";
import { SIGNED_OUT_SCREENS } from "../support/screens";
import { firstPaintBackground } from "../support/theme";
import { TUESDAY_NOON, openPractice, seedPlan, signInFresh } from "../support/practice";

// 011 US1: with no stored choice every screen follows the system theme, live and without animation.
// Each test signs in as its own user: the stored theme choice would otherwise leak between tests.
let personaCount = 0;
const fresh = () => {
  const id = `${Date.now().toString(36)}-${process.pid}-${personaCount++}`;
  return { sub: `e2e-theme-${id}`, email: `theme.${id}@example.test` };
};
const DARK_PAGE = "rgb(20, 21, 28)";
const LIGHT_PAGE = "rgb(244, 244, 248)";

const pageColor = (page: import("@playwright/test").Page) =>
  page.evaluate(() => getComputedStyle(document.body).backgroundColor);

// The offline fallback paints its background on <body> (013 US5: shared token stylesheet).
const htmlColor = (page: import("@playwright/test").Page) =>
  page.evaluate(() => getComputedStyle(document.body).backgroundColor);

test("a new user in a light scheme sees the light theme with the System preference", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "light" });
  await signIn(page, fresh());
  await expect(page.locator("html")).not.toHaveAttribute("data-theme", /.*/);
  await expect(page.locator("html")).toHaveAttribute("data-theme-preference", "system");
  expect(await pageColor(page)).toBe(LIGHT_PAGE);
});

test("switching the system scheme switches the page with no navigation", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "light" });
  await signIn(page, fresh());
  expect(await pageColor(page)).toBe(LIGHT_PAGE);

  // A marker on window survives only while the document is not reloaded.
  await page.evaluate(() => ((window as unknown as { __kept: boolean }).__kept = true));

  await page.emulateMedia({ colorScheme: "dark" });
  await expect.poll(() => pageColor(page)).toBe(DARK_PAGE);
  await page.emulateMedia({ colorScheme: "light" });
  await expect.poll(() => pageColor(page)).toBe(LIGHT_PAGE);
  expect(await page.evaluate(() => (window as unknown as { __kept?: boolean }).__kept)).toBe(true);
});

test("a system switch leaves no running color animation", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "light" });
  await signIn(page, fresh());
  // The page's colors follow the scheme before its change event runs, and reading them (the poll
  // below) can start transitions that the app only cancels in that event. This listener is added
  // after the app's, so it runs right after the app has handled the switch.
  await page.evaluate(() => {
    window.matchMedia("(prefers-color-scheme: light)").addEventListener("change", () => {
      (window as unknown as { __switchAnimations: number }).__switchAnimations = document.getAnimations().length;
    });
  });
  await page.emulateMedia({ colorScheme: "dark" });
  await expect.poll(() => pageColor(page)).toBe(DARK_PAGE);
  await expect.poll(() => page.evaluate(() => (window as unknown as { __switchAnimations?: number }).__switchAnimations)).toBe(0);
  await expect(page.locator("html")).not.toHaveAttribute("data-theme-switching", /.*/);
  expect(await page.evaluate(() => document.getAnimations().length)).toBe(0);
});

// 011 US2: choosing a theme in the account menu applies at once, is announced, and is stored.
const openPanel = async (page: Page) => {
  await page.locator("#account-menu-trigger").click();
  await expect(page.locator("#account-menu-panel")).toBeVisible();
};

test("US2-1: the control fits the panel at 320 wide in Portuguese", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 700 });
  await signIn(page, fresh());
  await openPanel(page);

  const items = page.locator("#theme-options button");
  await expect(page.locator("#theme-label")).toBeVisible();
  await expect(items).toHaveCount(3);
  await expect(page.locator("#theme-options [aria-pressed=true]")).toHaveCount(1);

  const boxes = await items.evaluateAll((els) =>
    els.map((el) => {
      const r = el.getBoundingClientRect();
      const cs = getComputedStyle(el);
      return {
        top: Math.round(r.top),
        height: Math.round(r.height),
        fits: el.scrollWidth <= el.clientWidth,
        fill: cs.backgroundColor,
        weight: Number(cs.fontWeight),
        pressed: el.getAttribute("aria-pressed") === "true",
      };
    }),
  );
  expect(new Set(boxes.map((b) => b.top)).size).toBe(1);
  expect(new Set(boxes.map((b) => b.height)).size).toBe(1);
  for (const b of boxes) {
    expect(b.height).toBeGreaterThanOrEqual(44);
    expect(b.fits).toBe(true);
  }
  const pressed = boxes.find((b) => b.pressed)!;
  // Segmented control (02 § 2.3): the selected option is filled; the weight stays 500.
  for (const b of boxes.filter((x) => !x.pressed)) {
    expect(pressed.fill).not.toBe(b.fill);
    expect(pressed.weight).toBe(b.weight);
  }

  const inside = await page.evaluate(() => {
    const panel = document.getElementById("account-menu-panel")!.getBoundingClientRect();
    const group = document.getElementById("theme-options")!;
    const g = group.getBoundingClientRect();
    return g.left >= panel.left && g.right <= panel.right && group.scrollWidth <= group.clientWidth;
  });
  expect(inside).toBe(true);
});

test("US2-2: Dark applies in place, is announced, and Saved shows then clears", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "light" });
  await signIn(page, fresh());
  await openPanel(page);
  await page.evaluate(() => ((window as unknown as { __kept: boolean }).__kept = true));

  await page.locator("#theme-option-dark").click();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "dark");
  expect(await pageColor(page)).toBe(DARK_PAGE);
  await expect(page.locator("#theme-option-dark")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#theme-announcement")).toHaveText("Tema: escuro");
  await expect(page.locator("#theme-save-status")).toContainText("Salvo");
  await expect(page.locator("#theme-save-status")).toBeEmpty({ timeout: 6000 });
  expect(await page.evaluate(() => (window as unknown as { __kept?: boolean }).__kept)).toBe(true);
});

test("US2-3: the stored choice follows the account into a new browser context", async ({ page, browser }) => {
  const unique = Date.now().toString(36);
  const persona = { sub: `e2e-theme-second-${unique}`, email: `theme.second.${unique}@example.test` };
  await page.emulateMedia({ colorScheme: "light" });
  await signIn(page, persona);
  await openPanel(page);
  await page.locator("#theme-option-dark").click();
  await expect(page.locator("#theme-save-status")).toContainText("Salvo");

  const context = await browser.newContext({ ignoreHTTPSErrors: true, colorScheme: "light" });
  try {
    const other = await context.newPage();
    await signIn(other, persona);
    await expect(other.locator("html")).toHaveAttribute("data-theme", "dark");
    expect(await pageColor(other)).toBe(DARK_PAGE);
  } finally {
    await context.close();
  }
});

test("US2-4: Light with a dark scheme ignores later scheme flips", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "dark" });
  await signIn(page, fresh());
  await openPanel(page);
  await page.locator("#theme-option-light").click();
  await expect.poll(() => pageColor(page)).toBe(LIGHT_PAGE);

  await page.emulateMedia({ colorScheme: "light" });
  await page.emulateMedia({ colorScheme: "dark" });
  expect(await pageColor(page)).toBe(LIGHT_PAGE);
  await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
});

test("rapid changes Dark, Light, System end with System pressed and stored", async ({ page }) => {
  await signIn(page, fresh());
  await openPanel(page);
  await page.locator("#theme-option-dark").click();
  await page.locator("#theme-option-light").click();
  await page.locator("#theme-option-system").click();
  await expect(page.locator("#theme-option-system")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#theme-save-status")).toContainText("Salvo");

  await page.reload();
  await expect(page.locator("html")).toHaveAttribute("data-theme-preference", "system");
  await openPanel(page);
  await expect(page.locator("#theme-option-system")).toHaveAttribute("aria-pressed", "true");
});

// 011 US5: the existing screens are readable and consistent in light.
const setLight = async (page: Page) => {
  await page.emulateMedia({ colorScheme: "light" });
  await signIn(page, fresh());
  await openPanel(page);
  await page.locator("#theme-option-light").click();
  await expect(page.locator("#theme-option-light")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#theme-save-status")).toContainText("Salvo");
  await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
  await page.keyboard.press("Escape");
};

test("US5-1: in light every operable control keeps the control border color", async ({ page }) => {
  await setLight(page);
  for (const path of ["/exercises/new", "/plan", "/practice"]) {
    await page.goto(path);
    await page.locator("h1").first().waitFor();
    const report = await page.evaluate(() => {
      const control = getComputedStyle(document.documentElement).getPropertyValue("--fm-color-border-control").trim();
      const probe = document.createElement("i");
      probe.style.borderColor = control;
      probe.style.borderStyle = "solid";
      document.body.appendChild(probe);
      const expected = getComputedStyle(probe).borderTopColor;
      probe.remove();

      const selector = "input:not([type=hidden]):not([type=checkbox]):not([type=radio]), select, textarea, button, [role=switch]";
      const offenders: string[] = [];
      for (const el of Array.from(document.querySelectorAll<HTMLElement>(selector))) {
        const r = el.getBoundingClientRect();
        const cs = getComputedStyle(el);
        if (r.width === 0 || r.height === 0 || cs.visibility === "hidden") continue;
        if (el.closest(".fm-media, .top-bar, #account-menu-panel [id^=theme-]")) continue;
        if (parseFloat(cs.borderTopWidth) === 0) continue; // borderless: text-like or filled
        if (["aria-pressed", "aria-checked", "aria-selected"].some((a) => el.getAttribute(a) === "true")) continue;
        if (cs.borderTopColor === cs.backgroundColor || cs.borderTopColor === "rgba(0, 0, 0, 0)") continue; // filled
        if (cs.borderTopColor !== expected) offenders.push(`${el.tagName}#${el.id}.${el.className}: ${cs.borderTopColor}`);
      }
      return offenders;
    });
    expect(report, `controls off border.control on ${path}`).toEqual([]);
  }
});

test.describe("US5-3", () => {
  test.use({ timezoneId: "America/Sao_Paulo" });

  test("the clip player area is #0c0d12 in both themes", async ({ page }) => {
    await page.clock.install({ time: TUESDAY_NOON });
    await signInFresh(page);
    await installFakePlayer(page);
    await seedPlan(page, [
      { day: 2, count: 1, duration_minutes: 10, clips: [{ video_id: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: false }] },
    ]);
    await openPractice(page);
    await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "ready");

    for (const theme of ["dark", "light"]) {
      await page.evaluate((t) => document.documentElement.setAttribute("data-theme", t), theme);
      const bg = await page.locator("#practice-player .clip-player-video").evaluate((el) => getComputedStyle(el).backgroundColor);
      expect(bg, theme).toBe("rgb(12, 13, 18)");
    }
  });
});

// 011 US3: no frame is painted in the wrong theme; signed-out, error and offline pages follow the system.
const storePreference = async (page: Page, preference: "dark" | "light") => {
  await signIn(page, fresh());
  await openPanel(page);
  await page.locator(`#theme-option-${preference}`).click();
  await expect(page.locator(`#theme-option-${preference}`)).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("#theme-save-status")).toContainText("Salvo");
  await page.keyboard.press("Escape");
};

for (const [preference, scheme, expected] of [
  ["light", "dark", LIGHT_PAGE],
  ["dark", "light", DARK_PAGE],
] as const) {
  test(`US3-1: preference ${preference} against a ${scheme} scheme paints ${preference} on every first frame`, async ({ page }) => {
    await page.emulateMedia({ colorScheme: scheme });
    await storePreference(page, preference);

    // With app.js held back only the server-rendered attributes and the stylesheet decide the paint.
    for (let i = 0; i < 10; i++) {
      expect(await firstPaintBackground(page, "/plan"), `plan load ${i}`).toBe(expected);
    }
    for (const path of ["/practice", "/plan", "/practice", "/plan"]) {
      expect(await firstPaintBackground(page, path), `load of ${path}`).toBe(expected);
    }
    // And with the bundle running, navigating between the two keeps it.
    await page.goto("/plan");
    await page.goto("/practice");
    expect(await pageColor(page)).toBe(expected);
  });
}

for (const scheme of ["dark", "light"] as const) {
  test(`US3-2: signed-out sign-in, terms, privacy, 404 and 500 follow a ${scheme} scheme`, async ({ page }) => {
    await page.emulateMedia({ colorScheme: scheme });
    for (const { name, path } of SIGNED_OUT_SCREENS) {
      await page.goto(path);
      await expect(page.locator("html"), name).not.toHaveAttribute("data-theme", /.*/);
      await expect(page.locator("html"), name).not.toHaveAttribute("data-theme-preference", /.*/);
      expect(await pageColor(page), name).toBe(scheme === "dark" ? DARK_PAGE : LIGHT_PAGE);
    }
  });
}

test("US3-3: signed in with Light and a dark scheme, terms and privacy are light", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "dark" });
  await storePreference(page, "light");
  for (const path of ["/terms", "/privacy"]) {
    await page.goto(path);
    await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
    expect(await pageColor(page), path).toBe(LIGHT_PAGE);
  }
});

for (const scheme of ["dark", "light"] as const) {
  test(`US3-4: the offline fallback follows a ${scheme} scheme`, async ({ page, context }) => {
    await page.emulateMedia({ colorScheme: scheme });
    await page.goto("/");
    await page.evaluate(() => navigator.serviceWorker.ready);
    await page.reload();
    await page.waitForFunction(() => navigator.serviceWorker.controller !== null);

    await context.setOffline(true);
    try {
      await page.goto("/plan").catch(() => {});
      await expect(page.locator("a#try-again")).toBeVisible();
      await expect(page.locator("html")).not.toHaveAttribute("data-theme", /.*/);
      expect(await htmlColor(page)).toBe(scheme === "dark" ? DARK_PAGE : LIGHT_PAGE);

      const other = scheme === "dark" ? "light" : "dark";
      await page.emulateMedia({ colorScheme: other });
      await expect.poll(() => htmlColor(page)).toBe(other === "dark" ? DARK_PAGE : LIGHT_PAGE);
    } finally {
      await context.setOffline(false);
    }
  });
}

// 011 US4: a save that cannot complete keeps the choice for the visit and offers a retry.
// The armed fault is global to the server, so these tests run one after another.
test.describe("US4", () => {
  test.describe.configure({ mode: "serial" });

  async function failNextThemeSave(page: Page) {
    const csrf = await page.locator("meta[name='csrf-token']").getAttribute("content");
    const response = await page.request.post("/__test__/account/fail-next-theme-save", {
      form: { _csrf_token: csrf ?? "" },
    });
    expect(response.status()).toBeLessThan(300);
  }

  test("US4-1: a failed save keeps Light applied and shows Not saved with a 44-point retry", async ({ page }) => {
    await page.emulateMedia({ colorScheme: "dark" });
    await signIn(page, fresh());
    await failNextThemeSave(page);
    await openPanel(page);
    await page.locator("#theme-option-light").click();

    await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
    expect(await pageColor(page)).toBe(LIGHT_PAGE);
    await expect(page.locator("#theme-save-status [role=alert]")).toContainText("Não salvo");
    const retry = page.locator("#theme-save-retry");
    await expect(retry).toBeVisible();
    const box = await retry.boundingBox();
    expect(box!.height).toBeGreaterThanOrEqual(44);
  });

  test("US4-2: Try again saves, and a new context sees the choice", async ({ page, browser }) => {
    const persona = fresh();
    await page.emulateMedia({ colorScheme: "dark" });
    await signIn(page, persona);
    await failNextThemeSave(page);
    await openPanel(page);
    await page.locator("#theme-option-light").click();
    await page.locator("#theme-save-retry").click();

    await expect(page.locator("#theme-save-status")).toContainText("Salvo");
    await expect(page.locator("#theme-save-retry")).toHaveCount(0);

    const context = await browser.newContext({ ignoreHTTPSErrors: true, colorScheme: "dark" });
    try {
      const other = await context.newPage();
      await signIn(other, persona);
      await expect(other.locator("html")).toHaveAttribute("data-theme", "light");
    } finally {
      await context.close();
    }
  });

  test("US4-3: the unsaved choice survives in-app navigation, a reload shows the stored preference", async ({ page }) => {
    await page.emulateMedia({ colorScheme: "dark" });
    await signIn(page, fresh());
    await failNextThemeSave(page);
    await openPanel(page);
    await page.locator("#theme-option-light").click();
    await expect(page.locator("#theme-save-retry")).toBeVisible();

    for (const id of ["practice", "exercises", "plan", "practice"]) {
      await page.locator(`#nav-${id}`).click();
      await expect(page.locator(`#nav-${id}[aria-current=page]`)).toBeVisible();
      await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
    }
    await openPanel(page);
    await expect(page.locator("#theme-option-light")).toHaveAttribute("aria-pressed", "true");
    await expect(page.locator("#theme-save-retry")).toBeVisible();

    await page.reload();
    await expect(page.locator("html")).toHaveAttribute("data-theme-preference", "system");
    await expect(page.locator("html")).not.toHaveAttribute("data-theme", /.*/);
  });

  test("an offline choice is applied and shown as Not saved", async ({ page, context }) => {
    await page.emulateMedia({ colorScheme: "light" });
    await signIn(page, fresh());
    await openPanel(page);
    await context.setOffline(true);
    try {
      await page.locator("#theme-option-dark").click();
      await expect(page.locator("html")).toHaveAttribute("data-theme", "dark");
      await expect(page.locator("#theme-save-status")).toContainText("Não salvo", { timeout: 8000 });
    } finally {
      await context.setOffline(false);
    }
  });
});
