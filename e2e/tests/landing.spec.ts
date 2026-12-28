import { test, expect } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { signIn } from "../support/auth";
import { deleteAllPlans, loadStarterPlans } from "../support/gallery";
import { expectNoPageHScroll } from "../support/layout";
import { emulateScheme, type Scheme } from "../support/theme";

// 017 US1: the public landing page (contracts/ui-landing.md §§ 1-3).

test("the sections come in order and the questions start closed", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/");

  const order = await page.locator("main#main > section").evaluateAll((nodes) => nodes.map((node) => node.id));
  expect(order).toEqual(["landing-hero", "landing-demo-section", "landing-facts", "features", "how", "plans", "faq", "landing-closing"]);

  await expect(page.locator("h1")).toHaveCount(1);
  await expect(page.locator(".landing-gradient-word")).toHaveCount(1);
  await expect(page.locator("#landing-feature-cards > li")).toHaveCount(3);
  await expect(page.locator(".landing-fact")).toHaveCount(4);
  await expect(page.locator("#landing-steps > li")).toHaveCount(3);
  await expect(page.locator("details.landing-question")).toHaveCount(5);
  await expect(page.locator("details.landing-question[open]")).toHaveCount(0);
});

test("the top bar stays at the top while scrolling", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/");

  for (const y of [0, 600, 1800, 3000]) {
    await page.evaluate((top) => window.scrollTo(0, top), y);
    const box = await page.locator("#landing-top-bar").boundingBox();
    expect(Math.round(box!.y)).toBe(0);
  }
});

test("at most one primary button is in view at any scroll position", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/");

  const inView = () =>
    page.locator(".primary-button").evaluateAll((nodes) =>
      nodes.filter((node) => {
        const r = node.getBoundingClientRect();
        const visible = r.width > 0 && r.height > 0 && getComputedStyle(node).visibility !== "hidden";
        return visible && r.bottom > 0 && r.top < window.innerHeight;
      }).map((node) => node.id),
    );

  expect(await inView()).toEqual(["landing-hero-cta"]);

  const height = await page.evaluate(() => document.documentElement.scrollHeight);
  for (let y = 0; y <= height; y += 300) {
    await page.evaluate((top) => window.scrollTo(0, top), y);
    expect((await inView()).length).toBeLessThanOrEqual(1);
  }
});

test("a question opens and closes from the keyboard", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/");

  const question = page.locator("#landing-q-free");
  await question.locator("summary").focus();
  await page.keyboard.press("Enter");
  await expect(question).toHaveAttribute("open", "");
  await page.keyboard.press("Enter");
  await expect(question).not.toHaveAttribute("open", "");
  await page.keyboard.press("Space");
  await expect(question).toHaveAttribute("open", "");
});

test("the bar links scroll to their sections without leaving the page", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/");

  for (const id of ["features", "how", "plans", "faq"]) {
    await page.locator(`#landing-nav a[href="#${id}"]`).click();
    await expect(page).toHaveURL(new RegExp(`/#${id}$`));
    await expect(page.locator(`#${id}`)).toBeInViewport();
  }
});

// 017 US2: every call to action but the gallery one leads to sign-in; signed-in visitors skip the page (contracts/routes.md).

test("each call to action reaches the sign-in screen in one step", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });

  for (const id of ["#landing-sign-in", "#landing-hero-cta", "#landing-closing-cta"]) {
    await page.goto("/");
    await page.locator(id).scrollIntoViewIfNeeded();
    await page.locator(id).click();
    await expect(page, id).toHaveURL(/\/sign-in$/);
    await expect(page.locator("#google-sign-in")).toBeVisible();
  }
});

// 060 US3: the plans section leads into the gallery with no sign-in. Gallery data is global, so
// these run serially on a known set of team plans.
test.describe("the plans section", () => {
  test.describe.configure({ mode: "serial" });

  test.beforeEach(async ({ request }) => {
    await deleteAllPlans(request);
    await loadStarterPlans(request);
  });

  test("the call to action opens the gallery with no sign-in", async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto("/");
    await page.locator("#landing-plans-cta").scrollIntoViewIfNeeded();
    await page.locator("#landing-plans-cta").click();

    await expect(page).toHaveURL(/\/gallery$/);
    await expect(page.locator("#google-sign-in")).toHaveCount(0);
  });

  for (const path of ["/", "/pt-BR"]) {
    test(`${path} shows three team cards that open readable plan pages`, async ({ page }) => {
      await page.setViewportSize({ width: 1440, height: 900 });
      await page.goto(path);

      const cards = page.locator("#landing-plans-list > li");
      await expect(cards).toHaveCount(3);
      await expect(page.locator("#landing-plans-list")).toHaveAttribute("class", /gallery-grid/);

      const keys = (await cards.evaluateAll((nodes) => nodes.map((node) => node.id))).map((id) => id.replace("landing-plan-", ""));
      expect(keys).toHaveLength(3);

      for (const key of keys) {
        await page.goto(path);
        await expect(page.locator(`#landing-plan-${key} a`)).toHaveAttribute("href", `/gallery/plans/${key}`);
        await page.locator(`#landing-plan-${key} a`).click();
        await expect(page).toHaveURL(new RegExp(`/gallery/plans/${key}$`));
        await expect(page.locator("#gallery-plan-title")).toBeVisible();
        await expect(page.locator("#google-sign-in")).toHaveCount(0);
      }
    });

    for (const scheme of ["light", "dark"] as Scheme[]) {
      test(`${path} axe AA finds no violations with the cards in ${scheme}`, async ({ page }) => {
        await emulateScheme(page, scheme);
        for (const width of [320, 1440]) {
          await page.setViewportSize({ width, height: 900 });
          await page.goto(path);
          await expect(page.locator("#landing-plans-list > li")).toHaveCount(3);
          const results = await new AxeBuilder({ page })
            .withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"])
            .withRules(["color-contrast"])
            .analyze();
          expect(results.violations).toEqual([]);
        }
      });
    }

    test(`${path} cards do not overflow from 320 to 1920`, async ({ page }) => {
      for (const width of [320, 768, 1024, 1920]) {
        await page.setViewportSize({ width, height: 900 });
        await page.goto(path);
        await expect(page.locator("#landing-plans-list > li")).toHaveCount(3);
        await expectNoPageHScroll(page);
      }
    });
  }
});

test("Start free appears only between the hero and the closing call and leads to sign-in", async ({ page }) => {
  // The landing scrolls smoothly; with reduced motion each scroll lands at once, so the button's
  // state is settled before it is checked or clicked.
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/");
  await expect(page.locator("#landing-start-free")).toBeHidden();

  await page.locator("#features").scrollIntoViewIfNeeded();
  await expect(page.locator("#landing-start-free")).toBeVisible();

  await page.locator("#landing-closing-cta").scrollIntoViewIfNeeded();
  await expect(page.locator("#landing-start-free")).toBeHidden();

  await page.locator("#features").scrollIntoViewIfNeeded();
  await expect(page.locator("#landing-start-free")).toBeVisible();
  await page.locator("#landing-start-free").click();
  await expect(page).toHaveURL(/\/sign-in$/);
});

test("a signed-in visitor opening / lands on the Plan", async ({ page }) => {
  await signIn(page, { sub: "e2e-landing-signed-in" });
  await page.goto("/");
  await expect(page).toHaveURL(/\/plan$/);
});

test("an old /?return_to= link is forwarded to the sign-in screen", async ({ page }) => {
  await page.goto("/?return_to=/practice");
  await expect(page).toHaveURL(/\/sign-in\?return_to=%2Fpractice$/);

  await page.goto("/?return_to=https://evil.example");
  await expect(page).toHaveURL(/\/sign-in$/);
});

test("signing out lands on the sign-in screen without the restricted notice", async ({ page }) => {
  await signIn(page, { sub: "e2e-landing-sign-out" });
  await page.locator("#account-menu-trigger").click();
  await page.locator("#sign-out").click();

  await expect(page).toHaveURL(/\/sign-in$/);
  await expect(page.locator("#notice-restricted")).toHaveCount(0);
  await expect(page.locator("#google-sign-in")).toBeVisible();
});
