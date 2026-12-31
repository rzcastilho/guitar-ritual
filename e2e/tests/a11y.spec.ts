import { test, expect, type Page } from "@playwright/test";
import { dismissWelcome, signIn } from "../support/auth";
import AxeBuilder from "@axe-core/playwright";
import { createExercise, openList, signInFresh } from "../support/exercises";
import { addFromLibrary, failNextChange, openPlan } from "../support/plans";
import { TUESDAY_NOON, openPractice, seedPlan, seedTempoEntries } from "../support/practice";
import { installFakePlayer } from "../support/clip_player";
import { delayNextLoad, expectIndicator, failNextLoad } from "../support/states";
import { SCREENS, FOUNDATION_SCREENS, SIGNED_OUT_SCREENS, isGated, isServed } from "../support/screens";

for (const path of SCREENS) {
  test(`axe finds no violations on ${path}`, async ({ page, request }) => {
    test.skip(!(await isServed(request, path)), "screen not served yet");
    if (isGated(path)) await signIn(page);
    await page.goto(path);
    const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
    expect(results.violations).toEqual([]);
    await expect(page.locator("h1")).toHaveCount(1);
    expect((await page.title()).trim().length).toBeGreaterThan(0);
  });
}

// 045: /progress joins the baseline scan, signed in, at both widths.
for (const width of [1440, 320]) {
  test(`axe finds no violations on /progress at ${width}`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await signIn(page, { sub: `e2e-axe-progress-${width}` });
    await page.goto("/progress");
    await page.locator("h1").first().waitFor();
    const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
    expect(results.violations).toEqual([]);
    expect((await page.title()).trim().length).toBeGreaterThan(0);
  });
}

test("titles are distinct across screens", async ({ page, request }) => {
  const seen = new Map<string, string>();
  let signedIn = false;
  for (const path of SCREENS) {
    if (!(await isServed(request, path))) continue;
    if (isGated(path) && !signedIn) {
      await signIn(page);
      signedIn = true;
    }
    await page.goto(path);
    const title = await page.title();
    expect(seen.get(title), `${path} shares its title with ${seen.get(title)}`).toBeUndefined();
    seen.set(title, path);
  }
});

// 010 US4-7 / SC-002: zero axe violations, including color-contrast, on the five screens at 1440 and 320.
for (const width of [1440, 320]) {
  for (const { name, path } of FOUNDATION_SCREENS) {
    test(`axe finds no violations on ${name} at ${width}`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      if (isGated(path)) await signIn(page, { sub: `e2e-axe-${width}` });
      await page.goto(path);
      await page.locator("h1").first().waitFor();
      const results = await new AxeBuilder({ page })
        .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
        .withRules(["color-contrast"])
        .analyze();
      expect(results.violations).toEqual([]);
    });
  }
}

// 011 US5 / SC-002: zero axe violations, including color-contrast, in both themes at 1440 and 320,
// with the account panel open on the gated screens.
for (const scheme of ["dark", "light"] as const) {
  for (const width of [1440, 320]) {
    for (const path of SCREENS) {
      test(`axe finds no violations on ${path} in ${scheme} at ${width}`, async ({ page, request }) => {
        test.skip(!(await isServed(request, path)), "screen not served yet");
        await page.emulateMedia({ colorScheme: scheme });
        await page.setViewportSize({ width, height: 900 });
        if (isGated(path)) await signIn(page, { sub: `e2e-axe-theme-${scheme}-${width}` });
        await page.goto(path);
        await page.locator("h1").first().waitFor();
        if (isGated(path)) {
          await page.locator("#account-menu-trigger").click();
          await expect(page.locator("#account-menu-panel")).toBeVisible();
        }
        const results = await new AxeBuilder({ page })
          .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
          .withRules(["color-contrast"])
          .analyze();
        expect(results.violations).toEqual([]);
      });
    }
  }
}

// 012 US1-4 / SC-002: zero axe violations in both themes on every system state
// (contracts/ui-states.md § 7).
async function expectNoViolations(page: Page) {
  const results = await new AxeBuilder({ page })
    .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
    .withRules(["color-contrast"])
    .analyze();
  expect(results.violations).toEqual([]);
}

for (const scheme of ["dark", "light"] as const) {
  test.describe(`system states in ${scheme}`, () => {
    test.use({ timezoneId: "America/Sao_Paulo", colorScheme: scheme });

    test("list skeleton and list failure", async ({ page }) => {
      await signInFresh(page);
      await createExercise(page, { name: "Escalas" });
      await openList(page);

      await delayNextLoad(page, "exercises", 1500);
      await page.locator("#exercise-search").fill("esc");
      await expect(page.locator("#exercises-region [data-skeleton]")).toBeVisible();
      await expectNoViolations(page);
      await expect(page.locator("#exercises-region [data-skeleton]")).toHaveCount(0, { timeout: 5000 });

      await failNextLoad(page, "exercises");
      await page.locator("#exercise-search").fill("esca");
      await expect(page.locator("#exercises-load-failed")).toBeVisible();
      await expectNoViolations(page);
    });

    test("plan failure, indicator states, banner with tag and pending items", async ({ page, context }) => {
      await signInFresh(page);
      await createExercise(page, { name: "Escalas", duration: "15" });
      await openPlan(page);
      await page.locator("#create-plan").click();
      await expect(page.locator("#day-1")).toBeVisible();
      await page.locator("#day-3-select").click();

      await failNextChange(page);
      await addFromLibrary(page, "Escalas");
      await expectIndicator(page, "#plan-save-indicator", "not_saved");
      await expectNoViolations(page);
      // The automatic retry may already have saved it while axe ran.
      await page.locator("#plan-save-retry").click({ timeout: 1000 }).catch(() => undefined);
      await expectIndicator(page, "#plan-save-indicator", "saved");
      await expectNoViolations(page);

      await context.setOffline(true);
      await addFromLibrary(page, "Escalas");
      await expect(page.locator("#offline-banner")).toBeVisible();
      await expect(page.locator("#offline-pending")).toBeVisible();
      await expect(page.locator(".plan-board [data-pending='true']").first()).toBeVisible();
      await expectNoViolations(page);
      await context.setOffline(false);

      await failNextLoad(page, "plan");
      await page.reload();
      await expect(page.locator("#plan-load-failed")).toBeVisible();
      await expectNoViolations(page);
    });

    test("session skeleton and failure", async ({ page }) => {
      await page.clock.install({ time: TUESDAY_NOON });
      await signInFresh(page);
      await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5 }]);

      await delayNextLoad(page, "practice", 1500);
      await page.goto("/practice");
      await expect(page.locator("#practice-engine [data-skeleton]")).toBeVisible();
      await expectNoViolations(page);
      await expect(page.locator("#practice-engine")).toHaveAttribute("data-view", "session", { timeout: 5000 });

      await failNextLoad(page, "practice");
      await page.goto("/practice");
      await expect(page.locator("#practice-load-failed")).toBeVisible();
      await expectNoViolations(page);
    });

    test("video failure", async ({ page }) => {
      await page.clock.install({ time: TUESDAY_NOON });
      await signInFresh(page);
      await installFakePlayer(page);
      await seedPlan(page, [
        {
          day: 2,
          count: 1,
          duration_minutes: 10,
          clips: [{ video_id: "removed0001", start: 5, end: 30, name: "Gone", loop: false }],
        },
      ]);
      await openPractice(page);
      await expect(page.locator("#practice-player")).toHaveAttribute("data-status", "failed");
      await expectNoViolations(page);
    });
  });
}

// 013 FR-014 / contracts/ui-sign-in.md § 5: the public pages in both themes, every notice state on `/`,
// the keyboard order and the 44px targets.
const NOTICE_STATES = [
  { name: "none", path: "/sign-in" },
  { name: "restricted", path: "/plan" },
  { name: "canceled", path: "/sign-in?outcome=canceled" },
  { name: "failed", path: "/sign-in?outcome=failed" },
] as const;

for (const scheme of ["dark", "light"] as const) {
  test.describe(`sign-in screen in ${scheme}`, () => {
    test.use({ colorScheme: scheme });

    for (const { name, path } of SIGNED_OUT_SCREENS) {
      test(`axe finds no critical violations on ${name}`, async ({ page }) => {
        await page.goto(path);
        await page.locator("h1").first().waitFor();
        const results = await new AxeBuilder({ page })
          .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
          .analyze();
        expect(results.violations.filter((v) => v.impact === "critical")).toEqual([]);
      });
    }

    for (const { name, path } of NOTICE_STATES) {
      test(`axe finds no critical violations on /sign-in with the ${name} notice`, async ({ page }) => {
        await page.goto(path);
        await expect(page.locator("#google-sign-in")).toBeVisible();
        const results = await new AxeBuilder({ page })
          .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
          .analyze();
        expect(results.violations.filter((v) => v.impact === "critical")).toEqual([]);
      });
    }

    test("axe finds no critical violations on /sign-in with the blocked notice", async ({ page }) => {
      await page.addInitScript(() => {
        window.open = () => null;
      });
      await page.goto("/sign-in");
      await page.locator("#google-sign-in").click();
      await expect(page.locator("#notice-blocked")).toBeVisible();
      const results = await new AxeBuilder({ page })
        .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
        .analyze();
      expect(results.violations.filter((v) => v.impact === "critical")).toEqual([]);
    });
  });
}

test("keyboard: Tab order on /sign-in and a visible focus ring on each stop", async ({ page }) => {
  await page.goto("/sign-in");
  // 066: the email field and its button sit between the Google button and the links to the terms.
  const order = [".skip-link", "#brand-lockup", "#google-sign-in", "#email-sign-in-address", "#email-sign-in-submit", "#terms-link", "#privacy-link"];
  for (const selector of order) {
    await page.keyboard.press("Tab");
    const focused = page.locator(selector);
    await expect(focused).toBeFocused();
    const outline = await focused.evaluate((node) => getComputedStyle(node).outlineStyle);
    expect(outline, `${selector} focus ring`).not.toBe("none");
  }
});

test("targets: 44px tall on the public pages", async ({ page }) => {
  const targets = [
    { path: "/sign-in", ids: ["#terms-link", "#privacy-link"] },
    { path: "/terms", ids: ["#back-link"] },
    { path: "/privacy", ids: ["#back-link"] },
    { path: "/offline", ids: ["#try-again"] },
  ];
  for (const { path, ids } of targets) {
    await page.goto(path);
    for (const id of ids) {
      // The back link's target extends above and below its text through `::before` (02 § 6.4).
      const height = await page.locator(id).evaluate((e) => {
        const before = getComputedStyle(e, "::before");
        const grow = (side: string) => (before.position === "absolute" ? Math.max(0, -parseFloat(before.getPropertyValue(side)) || 0) : 0);
        return e.getBoundingClientRect().height + grow("top") + grow("bottom");
      });
      expect(height, `${path} ${id}`).toBeGreaterThanOrEqual(44);
    }
  }
});

// 027: zero axe violations, including color-contrast, on /progress with sample and with real data, in both themes at 1440 and 320.
for (const scheme of ["dark", "light"] as const) {
  for (const width of [1440, 320]) {
    test.describe(`progress in ${scheme} at ${width}`, () => {
      test.use({ timezoneId: "America/Sao_Paulo", colorScheme: scheme });

      test("sample and populated states", async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await page.clock.install({ time: TUESDAY_NOON });
        await signInFresh(page);

        await page.goto("/progress");
        // The welcome replays when this page loads before the server has stored it as seen.
        await dismissWelcome(page);
        await expect(page.locator("#progress-sample-tag")).toBeVisible();
        await expectNoViolations(page);

        await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, start_bpm: 80, target_bpm: 120 }]);
        await seedTempoEntries(page, [
          { exercise_name: "Seeded exercise 2", bpm: 80, logged_at: "2026-12-07T15:00:00Z" },
          { exercise_name: "Seeded exercise 2", bpm: 104, logged_at: "2026-12-08T14:00:00Z" },
          { exercise_name: "Removed exercise", bpm: 70, logged_at: "2026-12-08T13:00:00Z" },
        ]);
        await page.goto("/progress");
        await expect(page.locator("#progress-stats")).toBeVisible();
        await expect(page.locator("#progress-sample-tag")).toHaveCount(0);
        await expect(page.locator("#progress-rows > li").first()).toBeVisible();
        await expectNoViolations(page);
      });
    });
  }
}

// 028: zero axe violations on the week bar in current, past, empty, earliest and failed states, in both themes at 1440 and 320.
for (const scheme of ["dark", "light"] as const) {
  for (const width of [1440, 320]) {
    test.describe(`progress weeks in ${scheme} at ${width}`, () => {
      test.use({ timezoneId: "America/Sao_Paulo", colorScheme: scheme });

      test("current, empty, earliest and failed states", async ({ page }) => {
        await page.setViewportSize({ width, height: 900 });
        await page.clock.install({ time: TUESDAY_NOON });
        await signInFresh(page);
        await seedPlan(page, [{ day: 2, count: 1, duration_minutes: 5, start_bpm: 80, target_bpm: 120 }]);
        await seedTempoEntries(page, [{ exercise_name: "Seeded exercise 2", bpm: 80, logged_at: "2026-11-25T15:00:00Z" }]);

        await page.goto("/progress");
        await expect(page.locator("#progress-week-empty")).toBeVisible();
        await expectNoViolations(page);

        await page.locator("#progress-week-previous").click();
        await expect(page.locator("#progress-week-empty")).toBeVisible();
        await expect(page).toHaveURL(/week=2026-11-30/);
        await expectNoViolations(page);

        await page.locator("#progress-week-previous").click();
        await expect(page).toHaveURL(/week=2026-11-23/);
        await expect(page.locator("#progress-week-empty")).toHaveCount(0);
        await expect(page.locator("#progress-week-previous")).toHaveAttribute("aria-disabled", "true");
        await expectNoViolations(page);

        await failNextLoad(page, "progress");
        await page.locator("#progress-week-next").click();
        await expect(page.locator("#progress-load-failed")).toBeVisible();
        await expect(page.locator("#progress-stats")).toHaveCount(0);
        await expectNoViolations(page);
      });
    });
  }
}

// 035: zero axe violations, including color-contrast, on /account/export in both languages and both themes.
for (const locale of ["pt-BR", "en-US"] as const) {
  for (const scheme of ["dark", "light"] as const) {
    test.describe(`export screen in ${locale}, ${scheme}`, () => {
      test.use({ locale, colorScheme: scheme });

      test("axe finds no violations on /account/export", async ({ page }) => {
        await signInFresh(page);
        await page.goto("/account/export");
        await expect(page.locator("#data-export-title")).toBeVisible();
        await expect(page.locator("html")).toHaveAttribute("lang", locale);
        await expectNoViolations(page);
      });
    });
  }
}

// 036: zero axe violations, including color-contrast, on /account/delete in both languages and both themes.
for (const locale of ["pt-BR", "en-US"] as const) {
  for (const scheme of ["dark", "light"] as const) {
    test.describe(`delete screen in ${locale}, ${scheme}`, () => {
      test.use({ locale, colorScheme: scheme });

      test("axe finds no violations on /account/delete", async ({ page }) => {
        await signInFresh(page);
        await page.goto("/account/delete");
        await expect(page.locator("#account-delete-title")).toBeVisible();
        await expect(page.locator("html")).toHaveAttribute("lang", locale);
        await expectNoViolations(page);
      });
    });
  }
}
