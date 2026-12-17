import { test, expect, type Page } from "@playwright/test";
import { addFromLibrary, createExercise, createPlanBoard, openPlanBoard, seedPlan, signInFresh } from "../support/plans";
import { addClip, VIDEO_ID } from "../support/clips";
import { installFakePlayer } from "../support/clip_player";
import { MAX_COMPACT_HEADER_HEIGHT } from "../support/inset";

// 018 US2 (part 1): phone header, week-first plan, chips and the exercise editor (ui-contract § 2–4).

const box = async (page: Page, selector: string) => {
  const result = await page.locator(selector).first().boundingBox();
  expect(result, selector).not.toBeNull();
  return result!;
};

test.describe("phone, 390 px", () => {
  test.use({ viewport: { width: 390, height: 844 } });

  test("the header stays compact on plan, practice and exercises", async ({ page }) => {
    await signInFresh(page);
    for (const path of ["/plan", "/practice", "/exercises"]) {
      await page.goto(path);
      await expect(page.locator("#top-bar")).toBeVisible();
      const header = await box(page, "#top-bar");
      expect(header.height, path).toBeLessThanOrEqual(MAX_COMPACT_HEADER_HEIGHT);
      const trigger = await box(page, "#account-menu-trigger");
      expect(trigger.width, path).toBeGreaterThanOrEqual(44);
      expect(trigger.height, path).toBeGreaterThanOrEqual(44);
    }
  });

  test("opening and closing the account menu moves nothing", async ({ page }) => {
    await signInFresh(page);
    await createExercise(page, { name: "Escalas maiores", duration: "15" });
    for (const path of ["/exercises", "/plan"]) {
      await page.goto(path);
      await expect(page.locator("main")).toBeVisible();
      const probe = path === "/plan" ? "#plan-heading, #create-plan" : "#exercises-count";
      const before = await box(page, probe);
      await page.locator("#account-menu-trigger").click();
      await expect(page.locator("#account-menu-panel")).toBeVisible();
      const open = await box(page, probe);
      await page.keyboard.press("Escape");
      await expect(page.locator("#account-menu-panel")).toBeHidden();
      const closed = await box(page, probe);
      expect(open.x, path).toBe(before.x);
      expect(open.y, path).toBe(before.y);
      expect(closed.x, path).toBe(before.x);
      expect(closed.y, path).toBe(before.y);
    }
  });

  test("the library sits above the week with today in view and the page does not scroll", async ({ page }) => {
    await page.clock.install({ time: new Date("2026-12-09T15:00:00Z") }); // Wednesday
    await signInFresh(page);
    await seedPlan(page, [{ day: 1, count: 1, duration_minutes: 20 }, { day: 5, count: 1, duration_minutes: 20 }]);
    await openPlanBoard(page);

    const week = await box(page, "#plan-main");
    const library = await box(page, "#plan-library");
    // 045 (L8): the library comes first, the week follows it.
    expect(library.y + library.height).toBeLessThanOrEqual(week.y + 1);

    const card = await box(page, "#plan-week-card");
    await expect
      .poll(async () => {
        const today = await box(page, "#day-3");
        return today.x >= card.x - 1 && today.x + today.width <= card.x + card.width + 1;
      })
      .toBe(true);
    expect(await page.evaluate(() => window.scrollY)).toBe(0);
  });

  test("the filter chips fit their row and the category chips stay compact", async ({ page }) => {
    await signInFresh(page);
    await createExercise(page, { name: "Escalas maiores", duration: "15" });
    await page.goto("/exercises");
    const fits = await page.locator("#exercise-category-chips").evaluate((el) => el.scrollWidth <= el.clientWidth);
    expect(fits).toBe(true);

    await page.goto("/exercises/new");
    const fieldset = await box(page, "#exercise-category");
    const chips = await page.locator("#exercise-category .category-option").all();
    expect(chips.length).toBeGreaterThan(1);
    for (const chip of chips) {
      const b = (await chip.boundingBox())!;
      expect(b.width).toBeLessThan(fieldset.width / 2);
    }
  });
});

test.describe("desktop, 1440 px", () => {
  test.use({ viewport: { width: 1440, height: 900 } });

  test("the library stays in the left column and the account menu moves nothing", async ({ page }) => {
    await signInFresh(page);
    await createExercise(page, { name: "Escalas maiores", duration: "15" });
    await createPlanBoard(page);
    await addFromLibrary(page, "Escalas maiores");
    const library = await box(page, "#plan-library");
    const week = await box(page, "#plan-main");
    expect(library.x + library.width).toBeLessThanOrEqual(week.x + 1);

    const before = await box(page, "#plan-main");
    await page.locator("#account-menu-trigger").click();
    await expect(page.locator("#account-menu-panel")).toBeVisible();
    expect((await box(page, "#plan-main")).x).toBe(before.x);
  });

  test("the editor preview is at most 480 px wide and the clip fields share one top", async ({ page }) => {
    await signInFresh(page);
    await page.goto("/exercises/new");
    await expect(page.locator("#clips-section")).toBeVisible();
    await addClip(page, { url: `https://www.youtube.com/watch?v=${VIDEO_ID}`, start: "0:10", end: "0:40", name: "Solo" });
    // The preview opens from the clip's thumbnail (#52).
    await page.locator(".clip-row button.clip-thumb").first().click();
    await expect(page.locator("#clip-preview")).toBeVisible();

    const preview = await box(page, "#clip-preview .clip-player");
    expect(preview.width).toBeLessThanOrEqual(480);

    const tops = await page.locator(".clip-fields > .field").evaluateAll((els) => els.map((e) => e.getBoundingClientRect().top));
    expect(tops.length).toBe(4);
    for (const top of tops) expect(Math.abs(top - tops[0])).toBeLessThanOrEqual(1);
  });
});

// 018 US3 (part 2): avatar fallback, clip player text and the sign-in header (ui-contract § 3, 5, 9).

test.describe("copy, state and consistency polish", () => {
  test.use({ viewport: { width: 1440, height: 900 } });

  test("a failing profile photo shows initials, no broken image and no separator", async ({ page }) => {
    await signInFresh(page);
    await page.goto("/plan");
    const frame = page.locator("#account-menu-trigger .avatar-frame");
    await expect(frame.locator(".avatar-initials")).toBeVisible();

    const broken = await page
      .locator("#account-menu img")
      .evaluateAll((imgs) => imgs.filter((img) => (img as HTMLImageElement).getClientRects().length > 0 && !(img as HTMLImageElement).hidden));
    expect(broken).toHaveLength(0);
    await expect(page.locator("#account-menu hr, #account-menu [role=separator]")).toHaveCount(0);
  });

  test("clip time labels stay on one line and the loading box clears the title", async ({ page }) => {
    await installFakePlayer(page);
    await signInFresh(page);
    await page.goto("/exercises/new");
    await addClip(page, { url: `https://www.youtube.com/watch?v=${VIDEO_ID}`, start: "0:10", end: "0:40", name: "Solo" });
    await page.locator(".clip-row button.clip-thumb").first().click();
    await expect(page.locator("#clip-preview-player")).toBeVisible();

    for (const id of ["#clip-preview-player-elapsed", "#clip-preview-player-length"]) {
      const lines = await page.locator(id).evaluate((el) => {
        const range = document.createRange();
        range.selectNodeContents(el);
        return new Set([...range.getClientRects()].map((r) => Math.round(r.top))).size;
      });
      expect(lines, id).toBe(1);
    }

    // Show the loading state regardless of timing, then compare its box with the title's. Both are
    // read in the same task: the player becoming ready hides the loading box again.
    const { loading, title } = await page.evaluate(() => {
      const loadingEl = document.getElementById("clip-preview-player-loading")!;
      loadingEl.hidden = false;
      const rect = (el: Element) => {
        const r = el.getBoundingClientRect();
        return { x: r.x, y: r.y, width: r.width, height: r.height };
      };
      return { loading: rect(loadingEl), title: rect(document.getElementById("clip-preview-player-title")!) };
    });
    expect(loading.width * loading.height, "loading box is drawn").toBeGreaterThan(0);
    const apart =
      loading.x + loading.width <= title.x ||
      title.x + title.width <= loading.x ||
      loading.y + loading.height <= title.y ||
      title.y + title.height <= loading.y;
    expect(apart).toBe(true);
  });

  test("the sign-in logo edge lines up with the landing one", async ({ page }) => {
    await page.goto("/");
    const landing = await box(page, "#landing-top-bar .brand-lockup");
    await page.goto("/sign-in");
    const signIn = await box(page, "#top-bar .brand-lockup");
    expect(Math.abs(signIn.x - landing.x)).toBeLessThanOrEqual(1);
  });
});
