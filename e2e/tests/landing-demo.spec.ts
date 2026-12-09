import { test, expect } from "@playwright/test";

// 017 US3: the silent demo moves and can be paused (contracts/ui-landing.md § 3).

const timer = "#landing-demo-timer";
const current = "#landing-demo .metronome-mark[data-current]";

const state = (page: import("@playwright/test").Page) =>
  page.evaluate(
    ([t, c]) => ({
      timer: document.querySelector(t)!.textContent,
      beat: document.querySelector(c)?.id ?? null,
    }),
    [timer, current],
  );

test("the timer counts down and the beat moves", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/");

  await expect(page.locator("#landing-demo-toggle")).toBeVisible();
  await expect(page.locator(timer)).not.toHaveText("07:42");

  const beats = new Set<string | null>();
  for (let i = 0; i < 12; i++) {
    beats.add((await state(page)).beat);
    await page.waitForTimeout(150);
  }
  expect(beats.size).toBeGreaterThan(1);
});

test("pause freezes the demo and resume continues from the same values", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/");

  const toggle = page.locator("#landing-demo-toggle");
  await expect(page.locator(timer)).not.toHaveText("07:42");
  await toggle.click();

  await expect(toggle).toHaveAttribute("aria-pressed", "true");
  await expect(toggle).toHaveText("Retomar demonstração");
  const frozen = await state(page);
  await page.waitForTimeout(2000);
  expect(await state(page)).toEqual(frozen);

  await toggle.click();
  await expect(toggle).toHaveAttribute("aria-pressed", "false");
  await expect(page.locator(timer)).not.toHaveText(frozen.timer!);
});

test("reduced motion starts paused on 07:42 and beat 1", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.goto("/");

  const toggle = page.locator("#landing-demo-toggle");
  await expect(toggle).toHaveAttribute("aria-pressed", "true");
  await page.waitForTimeout(1500);
  await expect(page.locator(timer)).toHaveText("07:42");
  await expect(page.locator("#landing-demo-beat-1")).toHaveAttribute("data-current", "");
});

test("the demo never creates an AudioContext", async ({ page }) => {
  await page.addInitScript(() => {
    const w = window as unknown as Record<string, unknown>;
    w.__audioContexts = 0;
    for (const name of ["AudioContext", "webkitAudioContext"]) {
      const Original = w[name] as (new () => unknown) | undefined;
      if (!Original) continue;
      w[name] = function (...args: unknown[]) {
        (w.__audioContexts as number)++;
        return new (Original as new (...a: unknown[]) => unknown)(...args);
      };
    }
  });
  await page.goto("/");
  await page.waitForTimeout(1500);
  expect(await page.evaluate(() => (window as unknown as Record<string, number>).__audioContexts)).toBe(0);
});
