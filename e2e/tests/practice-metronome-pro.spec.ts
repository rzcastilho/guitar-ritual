import { test, expect, type Page } from "@playwright/test";
import { openPractice, seedPlan, signInFresh, timerSeconds } from "../support/practice";

// 069 US3 (SC-002, SC-003): on Free the speed trainer stays in the metronome well, marked "Pro";
// choosing it explains in place and touches neither the timer, the mode nor the tempo.

test.use({ locale: "en-US", timezoneId: "UTC" });

async function setTier(page: Page, tier: "free" | "pro") {
  const csrf = (await page.locator("meta[name='csrf-token']").getAttribute("content")) ?? "";
  const response = await page.request.post("/__test__/tier", { form: { tier, _csrf_token: csrf } });
  expect([200, 204]).toContain(response.status());
}

test.beforeEach(async ({ page }) => {
  await signInFresh(page);
  const weekday = ((new Date().getUTCDay() + 6) % 7) + 1;
  await seedPlan(page, [{ day: weekday, count: 1, duration_minutes: 5, tools: ["metronome"], start_bpm: 80, target_bpm: 100 }]);
});

async function expectUninterrupted(page: Page) {
  const explanation = page.locator("#pro-explanation");
  await expect(explanation).toBeVisible();
  await expect(page.locator("#metronome").locator("#pro-explanation")).toHaveCount(1);
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "fixed");
  await expect(page.locator("#metronome-mode-fixed")).toBeChecked();
  await expect(page.locator("#metronome-bpm")).toHaveAttribute("data-bpm", "80");

  const timer = await page.locator("#practice-timer").boundingBox();
  const box = await explanation.boundingBox();
  expect(timer).not.toBeNull();
  expect(box).not.toBeNull();
  const overlap = !(
    box!.x + box!.width <= timer!.x ||
    timer!.x + timer!.width <= box!.x ||
    box!.y + box!.height <= timer!.y ||
    timer!.y + timer!.height <= box!.y
  );
  expect(overlap).toBe(false);
}

for (const width of [1280, 320]) {
  test(`choosing Speed trainer on Free explains and never interrupts the session at ${width} points`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await setTier(page, "free");
    await openPractice(page);

    await expect(page.locator("#pro-tag-speed_trainer")).toHaveText("Pro");
    await expect(page.locator("#metronome-mode-trainer")).toBeEnabled();

    await page.locator("#practice-start").click();
    await expect(page.locator("#practice-pause")).toBeVisible();
    const before = await timerSeconds(page);

    await page.locator("label[for='metronome-mode-trainer']").click();
    await expectUninterrupted(page);

    // The timer keeps counting down and no second is skipped.
    await expect.poll(() => timerSeconds(page), { timeout: 5_000 }).toBeLessThan(before);
    expect(before - (await timerSeconds(page))).toBeLessThanOrEqual(5);
    await expect(page.locator("#practice-timer")).toBeVisible();

    // A second choice replaces the first explanation; Escape closes it.
    await page.locator("label[for='metronome-mode-trainer']").click();
    await expect(page.locator("#pro-explanation")).toHaveCount(1);
    await page.keyboard.press("Escape");
    await expect(page.locator("#pro-explanation")).toHaveCount(0);
    await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "fixed");
  });
}

test("the arrow keys and Space on the speed trainer radio explain instead of selecting it", async ({ page }) => {
  await setTier(page, "free");
  await openPractice(page);
  await page.locator("#metronome-mode-fixed").focus();
  await page.keyboard.press("ArrowRight");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "fixed");
  await expect(page.locator("#pro-explanation")).toBeVisible();
  await expect(page.locator("#metronome-mode-trainer")).toBeFocused();
  await page.keyboard.press("Space");
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "fixed");
});

test("a Pro account sees no mark and the trainer works as before", async ({ page }) => {
  await setTier(page, "pro");
  await openPractice(page);
  await expect(page.locator("#pro-tag-speed_trainer")).toHaveCount(0);
  await page.locator("#metronome-mode-trainer").check();
  await expect(page.locator("#practice-engine")).toHaveAttribute("data-metronome-mode", "trainer");
  await expect(page.locator("#pro-explanation")).toHaveCount(0);
});
